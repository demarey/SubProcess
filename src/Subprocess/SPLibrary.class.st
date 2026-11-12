"
I am the Shim: the C library `subprocess_shim` that performs the operating-system calls. I am the only class that knows its functions (see c/include/subprocess_shim.h); everybody else talks to me in terms of Commands, handles, bytes and Exit Statuses.

None of my calls ever waits, so calling me never freezes the image.

The C library is stateless: it keeps nothing between two calls. What it identifies a Child Process by is held here, in an SPShimHandle per child. I also remember the processes that were released while still running, and collect them once they have ended.

The library file is looked up by UFFI, first of all next to the image.
"
Class {
	#name : 'SPLibrary',
	#superclass : 'FFILibrary',
	#instVars : [
		'readBuffer',
		'osError',
		'released'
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

{ #category : 'private' }
SPLibrary >> close: aStreamNumber of: aHandle force: aBoolean [
	"Answer whether the stream is closed now. Unless forced, the Shim may still be delivering bytes it accepted and want to be asked again."

	| outcome |
	(aHandle hasStream: aStreamNumber) ifFalse: [ ^ true ].
	outcome := self
		           sp_close: (aHandle streamAt: aStreamNumber)
		           writeState: (self writeStateOf: aHandle for: aStreamNumber)
		           force: (aBoolean ifTrue: [ 1 ] ifFalse: [ 0 ])
		           osError: self osError.
	outcome = self wouldBlock ifTrue: [ ^ false ].
	aHandle forgetStream: aStreamNumber.
	^ true
]

{ #category : 'shim' }
SPLibrary >> closeStdin: aHandle [
	"Answer whether stdin is closed now; if not, ask again later"

	^ self close: self stdin of: aHandle force: false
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

{ #category : 'shim' }
SPLibrary >> exitStatusOf: aHandle [
	"nil while the Child Process runs"

	| status |
	status := self pollExitOf: aHandle process.
	status ifNotNil: [ aHandle markExitReported ].
	^ status
]

{ #category : 'private' }
SPLibrary >> flagsOf: aCommand [

	^ (aCommand mergesStderr ifTrue: [ self mergeStderrFlag ] ifFalse: [ 0 ])
	  + (aCommand showsConsole ifTrue: [ self showConsoleFlag ] ifFalse: [ 0 ])
]

{ #category : 'released children' }
SPLibrary >> forgetReleased [
	"The image was restarted: the remembered processes belong to another session"

	released := nil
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

{ #category : 'shim' }
SPLibrary >> kill: aHandle [

	self stop: aHandle with: [ :process | self sp_kill: process osError: self osError ]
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
SPLibrary >> newWriteStateFor: aStdinId [
	"The memory the Shim needs between two writes to that stdin: zeros, at an address that never changes. The null pointer if it needs none, or if stdin is not piped."

	| size state |
	size := self sp_write_state_size.
	(size = 0 or: [ aStdinId = SPShimHandle noStream ]) ifTrue: [ ^ ExternalAddress null ].
	state := ExternalAddress allocate: size.
	LibC memCopy: (ByteArray new: size) to: state size: size.
	^ state
]

{ #category : 'private' }
SPLibrary >> osError [
	"Where the Shim writes the operating-system error code of a call that failed"

	^ osError ifNil: [ osError := self newIntHolder ]
]

{ #category : 'shim' }
SPLibrary >> pidOf: aHandle [

	^ self sp_pid: aHandle process
]

{ #category : 'private' }
SPLibrary >> pollExitOf: aProcessId [
	"The Exit Status, or nil while the process runs. Once it answered a status, the process must not be polled again."

	| exited exitCode terminationSignal |
	exited := self newIntHolder.
	exitCode := self newIntHolder.
	terminationSignal := self newIntHolder.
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

{ #category : 'shim' }
SPLibrary >> read: aStreamNumber of: aHandle [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	| count |
	count := self
		         sp_read: (aHandle streamAt: aStreamNumber)
		         into: self readBuffer
		         capacity: self readBuffer size
		         osError: self osError.
	count > 0 ifTrue: [ ^ self readBuffer copyFrom: 1 to: count ].
	count = self wouldBlock ifTrue: [ ^ #[  ] ].
	count = self endOfStream ifTrue: [ ^ nil ].
	^ SPError signal: self lastErrorMessage
]

{ #category : 'private' }
SPLibrary >> readBuffer [

	^ readBuffer ifNil: [ readBuffer := ByteArray new: self class transferSize ]
]

{ #category : 'shim' }
SPLibrary >> release: aHandle [
	"Give the Child Process up without stopping it. If it still runs it is collected later, see #collectReleased."

	aHandle openStreamNumbers do: [ :each | self close: each of: aHandle force: true ].
	aHandle isExitReported
		ifTrue: [ self sp_release: aHandle process ]
		ifFalse: [ self released add: aHandle process ].
	self collectReleased
]

{ #category : 'released children' }
SPLibrary >> released [

	^ released ifNil: [ released := OrderedCollection new ]
]

{ #category : 'released children' }
SPLibrary >> releasedCount [
	"How many released processes have not been seen to end yet"

	^ self released size
]

{ #category : 'private - constants' }
SPLibrary >> showConsoleFlag [

	^ 2
]

{ #category : 'shim' }
SPLibrary >> signal: aSignalNumber to: aHandle [

	self stop: aHandle with: [ :process | self sp_signal: process number: aSignalNumber osError: self osError ]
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
	"Answer the handle of the new Child Process. anEnvironment is its complete environment as 'NAME=value' strings, or nil for the one of the image."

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
	streamIds := (0 to: 2) collect: [ :each | streamsHolder int64AtOffset: each * self sizeOfId ].
	^ SPShimHandle
		  process: (processHolder int64AtOffset: 0)
		  streams: streamIds
		  writeState: (self newWriteStateFor: streamIds first)
]

{ #category : 'private - constants' }
SPLibrary >> stdin [

	^ 0
]

{ #category : 'private' }
SPLibrary >> stop: aHandle with: aBlock [
	"A process whose end was reported is not signalled: its identifier may belong to another process by now"

	aHandle isExitReported ifFalse: [ self succeed: (aBlock value: aHandle process) ]
]

{ #category : 'private' }
SPLibrary >> succeed: anOutcome [

	anOutcome = self success ifFalse: [ SPError signal: self lastErrorMessage ]
]

{ #category : 'private - constants' }
SPLibrary >> success [

	^ 0
]

{ #category : 'shim' }
SPLibrary >> terminate: aHandle [

	self stop: aHandle with: [ :process | self sp_terminate: process osError: self osError ]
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

{ #category : 'shim' }
SPLibrary >> write: bytes startingAt: anIndex to: aHandle [
	"Answer how many bytes the Child Process took; 0 means: not now"

	| chunk count |
	chunk := bytes copyFrom: anIndex to: (anIndex + self class transferSize - 1 min: bytes size).
	count := self
		         sp_write: (aHandle streamAt: self stdin)
		         writeState: aHandle writeState
		         bytes: chunk
		         count: chunk size
		         osError: self osError.
	count >= 0 ifTrue: [ ^ count ].
	count = self wouldBlock ifTrue: [ ^ 0 ].
	^ SPBrokenPipe signal: self lastErrorMessage
]

{ #category : 'private' }
SPLibrary >> writeStateOf: aHandle for: aStreamNumber [
	"Only stdin has one"

	^ aStreamNumber = self stdin
		  ifTrue: [ aHandle writeState ]
		  ifFalse: [ ExternalAddress null ]
]
