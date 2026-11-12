"
I am the Shim: the C library `subprocess_shim` that performs the operating-system calls. I am the only class that knows its functions (see c/include/subprocess_shim.h); everybody else talks to me in terms of Commands, identifiers, bytes and Exit Statuses.

None of my calls ever waits, so calling me never freezes the image.

The C library is stateless: it keeps nothing between two calls. Spawning answers the identifiers of the process and of its piped Streams; their owners — SPChildProcess, SPChildInput, SPChildOutput — hold them and pass them back to me.

I keep only what belongs to no single owner: the processes that were released while still running, which I collect once they have ended, and the memory the C library needs between two writes to a stdin (on Windows; none elsewhere), which is an FFI matter the rest of the code never sees.

Three choices about how I am called, all measured on the read and the exit poll of one child:

- One Pharo Process at a time. Every shim message runs inside my mutex (see #exclusively:). The monitor of a Child Process cannot do this for me: what I keep is shared by all children, and the Poller can interrupt any other Pharo Process between a call to the C library and the reading of its outcome.
- The places the C library writes its answers to are mine and reused: one for the error code (#osError), three for the exit poll (#exitHolders), one for the bytes read (#readBuffer). The mutex is what makes sharing them safe. A fresh one per call would need no such argument, but it cost about a third more per call: a ByteArray given to the C library gets pinned, and that is slow for an object that lives for one call.
- Not one holder per Child Process. It would be no faster than a shared one, it would rely on the monitor of the child, which is not mine, it would put an FFI detail into the domain objects, and spawning and the released processes have no child to keep it in.

The library file is looked up by UFFI, first of all next to the image.
"
Class {
	#name : 'SPLibrary',
	#superclass : 'FFILibrary',
	#instVars : [
		'readBuffer',
		'osError',
		'exitHolders',
		'released',
		'writeStates',
		'mutex'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPLibrary class >> abiVersion [
	"The value of SP_ABI_VERSION in the header my calls were written against"

	^ 2
]

{ #category : 'accessing' }
SPLibrary class >> releaseVersion [
	"The release of github.com/demarey/CSubProcess whose binaries I work with"

	^ '0.1.0'
]

{ #category : 'accessing' }
SPLibrary class >> transferSize [
	"How many bytes one read or write moves at most"

	^ 65536
]

{ #category : 'released children' }
SPLibrary >> collectReleased [
	"Give up the released processes that have ended meanwhile"

	released := self released reject: [ :each | self giveUpIfEnded: each ]
]

{ #category : 'private - constants' }
SPLibrary >> endOfStream [

	^ -2
]

{ #category : 'private' }
SPLibrary >> ensureAbiVersion: anInteger [

	| found |
	found := self sp_abi_version.
	found = anInteger ifFalse: [
		SPLibraryVersionMismatch signal:
			'Expected version ' , anInteger printString , ' of the subprocess shim, found version ' , found printString ]
]

{ #category : 'private' }
SPLibrary >> ensureCompatible [

	self ensureAbiVersion: self class abiVersion
]

{ #category : 'private' }
SPLibrary >> flagsOf: aCommand [

	^ (aCommand mergesStderr ifTrue: [ self mergeStderrFlag ] ifFalse: [ 0 ])
	  + (aCommand showsConsole ifTrue: [ self showConsoleFlag ] ifFalse: [ 0 ])
]

{ #category : 'private' }
SPLibrary >> giveUpIfEnded: aProcessId [
	"Answer whether the process is gone. One that cannot be polled is gone as well."

	| ended |
	ended := [ (self pollExitOf: aProcessId) isNotNil ] on: SPError do: [ :error | true ].
	ended ifTrue: [ self sp_release: aProcessId ].
	^ ended
]

{ #category : 'private' }
SPLibrary >> intIn: aHolder [

	^ aHolder int32AtOffset: 0
]

{ #category : 'private' }
SPLibrary >> lastErrorMessage [

	^ self messageOfOsError: (self intIn: self osError)
]

{ #category : 'accessing - platform' }
SPLibrary >> macLibraryName [

	^ 'libsubprocess_shim.dylib'
]

{ #category : 'private - constants' }
SPLibrary >> mergeStderrFlag [

	^ 1
]

{ #category : 'private' }
SPLibrary >> messageOfOsError: anErrorCode [

	| message |
	message := ByteArray new: 512.
	self sp_error_message: anErrorCode into: message capacity: message size.
	^ (message copyFrom: 1 to: (message indexOf: 0) - 1) utf8Decoded
]

{ #category : 'private' }
SPLibrary >> newIdHolder: aCount [
	"Room for that many sp_id values"

	^ ByteArray new: aCount * self sizeOfId
]

{ #category : 'private' }
SPLibrary >> newIntHolder [

	^ ByteArray new: 4
]

{ #category : 'private' }
SPLibrary >> osError [
	"Where the C library writes the operating-system error code of a call that failed. It belongs to no Child Process: it is only meaningful between a call and the reading of its outcome, both inside #exclusively:. Whose error it is, is known by whoever sent me the message."

	^ osError ifNil: [ osError := self newIntHolder ]
]

{ #category : 'private' }
SPLibrary >> pollExitOf: aProcessId [
	"The Exit Status, or nil while the process runs. Once it answered a status, the process must not be polled again."

	| exited exitCode terminationSignal |
	exited := self exitHolders first.
	exitCode := self exitHolders second.
	terminationSignal := self exitHolders third.
	self succeed: (self
			 sp_poll_exit: aProcessId
			 exited: exited
			 exitCode: exitCode
			 terminationSignal: terminationSignal
			 osError: self osError).
	(self intIn: exited) = 0 ifTrue: [ ^ nil ].
	^ (self intIn: terminationSignal) = 0
		  ifTrue: [ SPExitStatus exitCode: (self intIn: exitCode) ]
		  ifFalse: [ SPExitStatus terminationSignal: (self intIn: terminationSignal) ]
]

{ #category : 'private' }
SPLibrary >> readBuffer [
	"Where the C library writes the bytes of a read. Reused: #read: answers a copy of what was read."

	^ readBuffer ifNil: [ readBuffer := ByteArray new: self class transferSize ]
]

{ #category : 'released children' }
SPLibrary >> released [

	^ released ifNil: [ released := OrderedCollection new ]
]

{ #category : 'released children' }
SPLibrary >> releasedCount [
	"How many released processes have not been seen to end yet"

	^ self exclusively: [ self released size ]
]

{ #category : 'private - constants' }
SPLibrary >> showConsoleFlag [

	^ 2
]

{ #category : 'private' }
SPLibrary >> sizeOfId [
	"sp_id is 64 bits wide on every platform"

	^ 8
]

{ #category : 'private - ffi' }
SPLibrary >> sp_abi_version [

	^ self ffiCall: #( int sp_abi_version #( ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_close: aStreamId writeState: aWriteState force: aFlag osError: anErrorHolder [

	^ self ffiCall: #( int sp_close #( int64 aStreamId , void * aWriteState , int aFlag , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_error_message: anErrorCode into: aByteArray capacity: aSize [

	^ self ffiCall: #( int sp_error_message #( int anErrorCode , void * aByteArray , int aSize ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_kill: aProcessId osError: anErrorHolder [

	^ self ffiCall: #( int sp_kill #( int64 aProcessId , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_pid: aProcessId [

	^ self ffiCall: #( long sp_pid #( int64 aProcessId ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_poll_exit: aProcessId exited: exited exitCode: exitCode terminationSignal: terminationSignal osError: anErrorHolder [

	^ self ffiCall: #( int sp_poll_exit #( int64 aProcessId , void * exited , void * exitCode , void * terminationSignal , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_read: aStreamId into: aByteArray capacity: aSize osError: anErrorHolder [

	^ self ffiCall: #( int sp_read #( int64 aStreamId , void * aByteArray , int aSize , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_release: aProcessId [

	^ self ffiCall: #( void sp_release #( int64 aProcessId ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_signal: aProcessId number: aSignalNumber osError: anErrorHolder [

	^ self ffiCall: #( int sp_signal #( int64 aProcessId , int aSignalNumber , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_spawn: program argv: argv envp: envp cwd: cwd stdin: stdinWiring stdout: stdoutWiring stderr: stderrWiring flags: flags process: processHolder streams: streamsHolder osError: anErrorHolder [

	^ self ffiCall: #( int sp_spawn #( void * program , void * argv , void * envp , void * cwd , int stdinWiring , int stdoutWiring , int stderrWiring , int flags , void * processHolder , void * streamsHolder , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_terminate: aProcessId osError: anErrorHolder [

	^ self ffiCall: #( int sp_terminate #( int64 aProcessId , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_write: aStreamId writeState: aWriteState bytes: aByteArray count: aSize osError: anErrorHolder [

	^ self ffiCall: #( int sp_write #( int64 aStreamId , void * aWriteState , void * aByteArray , int aSize , void * anErrorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_write_state_size [

	^ self ffiCall: #( int sp_write_state_size #( ) )
]

{ #category : 'shim' }
SPLibrary >> spawn: aCommand environment: anEnvironment [
	"Answer the identifiers of the new Child Process. anEnvironment is its complete environment as 'NAME=value' strings, or nil for the one of the image."

	^ self exclusively: [
		| arguments processHolder streamsHolder outcome streamIds |
		self collectReleased.
		arguments := SPSpawnArguments command: aCommand environment: anEnvironment.
		processHolder := self newIdHolder: 1.
		streamsHolder := self newIdHolder: 3.
		outcome := [
		           self
			           sp_spawn: arguments program
			           argv: arguments argumentVector
			           envp: arguments environment
			           cwd: arguments workingDirectory
			           stdin: aCommand stdinWiring shimCode
			           stdout: aCommand stdoutWiring shimCode
			           stderr: aCommand stderrWiring shimCode
			           flags: (self flagsOf: aCommand)
			           process: processHolder
			           streams: streamsHolder
			           osError: self osError ] ensure: [ arguments free ].
		outcome = self success ifFalse: [ SPSpawnFailed signal: aCommand program , ': ' , self lastErrorMessage ].
		streamIds := (0 to: 2) collect: [ :each | self idOrNil: (streamsHolder int64AtOffset: each * self sizeOfId) ].
		streamIds first ifNotNil: [ :stdinId | self allocateWriteStateFor: stdinId ].
		^ SPChildIdentifiers
			  process: (processHolder int64AtOffset: 0)
			  stdin: streamIds first
			  stdout: streamIds second
			  stderr: streamIds third ]
]

{ #category : 'private' }
SPLibrary >> succeed: anOutcome [

	anOutcome = self success ifFalse: [ SPError signal: self lastErrorMessage ]
]

{ #category : 'private - constants' }
SPLibrary >> success [

	^ 0
]

{ #category : 'accessing - platform' }
SPLibrary >> unixLibraryName [

	^ 'libsubprocess_shim.so'
]

{ #category : 'accessing - platform' }
SPLibrary >> win32LibraryName [

	^ 'subprocess_shim.dll'
]

{ #category : 'private - constants' }
SPLibrary >> wouldBlock [

	^ -1
]

{ #category : 'private' }
SPLibrary >> allocateWriteStateFor: aStdinId [
	"The memory the C library needs between two writes to that stdin: zeros, outside the Pharo heap, where it never moves. Nothing where it needs none."

	| size state |
	size := self sp_write_state_size.
	size = 0 ifTrue: [ ^ self ].
	state := ExternalAddress allocate: size.
	LibC memCopy: (ByteArray new: size) to: state size: size.
	self writeStates at: aStdinId put: state
]

{ #category : 'shim' }
SPLibrary >> close: aStreamId [
	"Answer whether the stream is closed now. If not, bytes accepted by a write are still on their way: ask again later."

	^ self exclusively: [ self close: aStreamId force: false ]
]

{ #category : 'private' }
SPLibrary >> close: aStreamId force: aBoolean [

	| outcome |
	outcome := self
		           sp_close: aStreamId
		           writeState: (self writeStateOf: aStreamId)
		           force: (aBoolean ifTrue: [ 1 ] ifFalse: [ 0 ])
		           osError: self osError.
	outcome = self wouldBlock ifTrue: [ ^ false ].
	self freeWriteStateOf: aStreamId.
	^ true
]

{ #category : 'shim' }
SPLibrary >> closeNow: aStreamId [
	"Close the stream at once, dropping bytes that are still on their way"

	self exclusively: [ self close: aStreamId force: true ]
]

{ #category : 'shim' }
SPLibrary >> exitStatusOf: aProcessId [
	"The Exit Status, or nil while the process runs. The exit is reported once: after I answered a status, the process must not be asked again, nor signalled."

	^ self exclusively: [ self pollExitOf: aProcessId ]
]

{ #category : 'shim' }
SPLibrary >> forget: aProcessId [
	"Give back the identifier of a process whose exit was reported"

	self exclusively: [ self sp_release: aProcessId ]
]

{ #category : 'private' }
SPLibrary >> freeWriteStateOf: aStreamId [

	(self writeStates removeKey: aStreamId ifAbsent: [ nil ]) ifNotNil: [ :state | state free ]
]

{ #category : 'private' }
SPLibrary >> idOrNil: anId [
	"nil for SP_NO_STREAM, the identifier of a Stream that is not piped to the image"

	^ anId = self noStream ifFalse: [ anId ]
]

{ #category : 'shim' }
SPLibrary >> kill: aProcessId [

	self exclusively: [ self succeed: (self sp_kill: aProcessId osError: self osError) ]
]

{ #category : 'private - constants' }
SPLibrary >> noStream [

	^ -1
]

{ #category : 'shim' }
SPLibrary >> pidOf: aProcessId [

	^ self sp_pid: aProcessId
]

{ #category : 'shim' }
SPLibrary >> read: aStreamId [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	^ self exclusively: [
		| count |
		count := self
			         sp_read: aStreamId
			         into: self readBuffer
			         capacity: self readBuffer size
			         osError: self osError.
		count > 0 ifTrue: [ ^ self readBuffer copyFrom: 1 to: count ].
		count = self wouldBlock ifTrue: [ ^ #[  ] ].
		count = self endOfStream ifTrue: [ ^ nil ].
		^ SPError signal: self lastErrorMessage ]
]

{ #category : 'shim' }
SPLibrary >> release: aProcessId [
	"Give up a process that may still be running, without stopping it. Nobody will ask for its exit any more, so I do, later: see #collectReleased."

	self exclusively: [
		self released add: aProcessId.
		self collectReleased ]
]

{ #category : 'released children' }
SPLibrary >> sessionStarted [
	"The image was restarted: what I remember belongs to another operating-system process. The write memory is not freed, it is gone with that process."

	self exclusively: [
		released := nil.
		writeStates := nil ]
]

{ #category : 'shim' }
SPLibrary >> signal: aSignalNumber to: aProcessId [

	self exclusively: [ self succeed: (self sp_signal: aProcessId number: aSignalNumber osError: self osError) ]
]

{ #category : 'shim' }
SPLibrary >> terminate: aProcessId [

	self exclusively: [ self succeed: (self sp_terminate: aProcessId osError: self osError) ]
]

{ #category : 'shim' }
SPLibrary >> write: bytes startingAt: anIndex to: aStreamId [
	"Answer how many bytes the Child Process took; 0 means: not now"

	^ self exclusively: [
		| chunk count |
		chunk := bytes copyFrom: anIndex to: (anIndex + self class transferSize - 1 min: bytes size).
		count := self
			         sp_write: aStreamId
			         writeState: (self writeStateOf: aStreamId)
			         bytes: chunk
			         count: chunk size
			         osError: self osError.
		count >= 0 ifTrue: [ ^ count ].
		count = self wouldBlock ifTrue: [ ^ 0 ].
		^ SPBrokenPipe signal: self lastErrorMessage ]
]

{ #category : 'private' }
SPLibrary >> writeStateOf: aStreamId [
	"The null pointer for a stream that has none: an output, or a stdin where the C library needs none"

	^ self writeStates at: aStreamId ifAbsent: [ ExternalAddress null ]
]

{ #category : 'private' }
SPLibrary >> writeStates [
	"stdin identifier -> the memory the C library needs between two writes to it"

	^ writeStates ifNil: [ writeStates := Dictionary new ]
]

{ #category : 'private' }
SPLibrary >> exclusively: aBlock [
	"Let one Pharo Process at a time talk to the C library. What I keep is shared by every Child Process, and the Poller can interrupt any other Pharo Process between a call and the reading of its outcome. The C library never waits, so nobody is kept out for long. Measured cost: about a third of a microsecond per call."

	^ self mutex critical: aBlock
]

{ #category : 'private' }
SPLibrary >> mutex [
	"Created with me. Lazily only for an instance that an image kept from before I had one."

	^ mutex ifNil: [ mutex := Mutex new ]
]

{ #category : 'initialization' }
SPLibrary >> initialize [

	super initialize.
	mutex := Mutex new
]

{ #category : 'private' }
SPLibrary >> exitHolders [
	"Where the C library writes the three answers of an exit poll: whether the process has ended, its exit code, the signal that ended it. Reused for every poll, like #osError; the C library writes the last two whenever it reports an end, so nothing is left over from the poll of another process."

	^ exitHolders ifNil: [ exitHolders := (1 to: 3) collect: [ :each | self newIntHolder ] ]
]
