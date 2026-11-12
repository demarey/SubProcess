"
I am the Shim: the C library `subprocess_shim` that performs the operating-system calls. I am the only class that knows its functions (see c/include/subprocess_shim.h); everybody else talks to me in terms of Commands, handles, bytes and Exit Statuses.

None of my calls ever waits, so calling me never freezes the image.

The library file is looked up by UFFI, first of all next to the image.
"
Class {
	#name : 'SPLibrary',
	#superclass : 'FFILibrary',
	#instVars : [
		'readBuffer'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPLibrary class >> abiVersion [
	"The value of SP_ABI_VERSION in the header my calls were written against"

	^ 1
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

{ #category : 'shim' }
SPLibrary >> closeStdin: aHandle [
	"Answer whether stdin is closed now; if not, the Shim is still delivering bytes and wants to be asked again"

	^ (self sp_close_stdin: aHandle) = self success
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

	| exited exitCode terminationSignal |
	exited := self newIntHolder.
	exitCode := self newIntHolder.
	terminationSignal := self newIntHolder.
	self succeed: (self sp_poll_exit: aHandle exited: exited exitCode: exitCode terminationSignal: terminationSignal) on: aHandle.
	(self intIn: exited) = 0 ifTrue: [ ^ nil ].
	^ (self intIn: terminationSignal) = 0
		  ifTrue: [ SPExitStatus exitCode: (self intIn: exitCode) ]
		  ifFalse: [ SPExitStatus terminationSignal: (self intIn: terminationSignal) ]
]

{ #category : 'private' }
SPLibrary >> flagsOf: aCommand [

	^ (aCommand mergesStderr ifTrue: [ self mergeStderrFlag ] ifFalse: [ 0 ])
	  + (aCommand showsConsole ifTrue: [ self showConsoleFlag ] ifFalse: [ 0 ])
]

{ #category : 'private' }
SPLibrary >> intIn: aHolder [

	^ aHolder int32AtOffset: 0
]

{ #category : 'shim' }
SPLibrary >> kill: aHandle [

	self succeed: (self sp_kill: aHandle) on: aHandle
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
SPLibrary >> messageOfLastErrorOn: aHandle [

	^ self messageOfOsError: (self sp_os_error: aHandle)
]

{ #category : 'private' }
SPLibrary >> newIntHolder [

	^ ByteArray new: 4
]

{ #category : 'private' }
SPLibrary >> newPointerHolder [

	^ ByteArray new: FFIExternalType pointerSize
]

{ #category : 'shim' }
SPLibrary >> pidOf: aHandle [

	^ self sp_pid: aHandle
]

{ #category : 'shim' }
SPLibrary >> read: aStreamNumber of: aHandle [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	| count |
	count := self sp_read: aHandle stream: aStreamNumber into: self readBuffer capacity: self readBuffer size.
	count > 0 ifTrue: [ ^ self readBuffer copyFrom: 1 to: count ].
	count = self wouldBlock ifTrue: [ ^ #[  ] ].
	count = self endOfStream ifTrue: [ ^ nil ].
	^ SPError signal: (self messageOfLastErrorOn: aHandle)
]

{ #category : 'private' }
SPLibrary >> readBuffer [

	^ readBuffer ifNil: [ readBuffer := ByteArray new: self class transferSize ]
]

{ #category : 'shim' }
SPLibrary >> release: aHandle [

	self sp_release: aHandle
]

{ #category : 'private - constants' }
SPLibrary >> showConsoleFlag [

	^ 2
]

{ #category : 'shim' }
SPLibrary >> signal: aSignalNumber to: aHandle [

	self succeed: (self sp_signal: aHandle number: aSignalNumber) on: aHandle
]

{ #category : 'private - ffi' }
SPLibrary >> sp_abi_version [

	^ self ffiCall: #( int sp_abi_version #( ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_close_stdin: aHandle [

	^ self ffiCall: #( int sp_close_stdin #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_error_message: anErrorCode into: aByteArray capacity: aSize [

	^ self ffiCall: #( int sp_error_message #( int anErrorCode , void * aByteArray , int aSize ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_kill: aHandle [

	^ self ffiCall: #( int sp_kill #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_os_error: aHandle [

	^ self ffiCall: #( int sp_os_error #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_pid: aHandle [

	^ self ffiCall: #( long sp_pid #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_poll_exit: aHandle exited: exited exitCode: exitCode terminationSignal: terminationSignal [

	^ self ffiCall: #( int sp_poll_exit #( void * aHandle , void * exited , void * exitCode , void * terminationSignal ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_read: aHandle stream: aStreamNumber into: aByteArray capacity: aSize [

	^ self ffiCall: #( int sp_read #( void * aHandle , int aStreamNumber , void * aByteArray , int aSize ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_release: aHandle [

	^ self ffiCall: #( void sp_release #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_signal: aHandle number: aSignalNumber [

	^ self ffiCall: #( int sp_signal #( void * aHandle , int aSignalNumber ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_spawn: program argv: argv envp: envp cwd: cwd stdin: stdinWiring stdout: stdoutWiring stderr: stderrWiring flags: flags out: handleHolder osError: errorHolder [

	^ self ffiCall: #( int sp_spawn #( void * program , void * argv , void * envp , void * cwd , int stdinWiring , int stdoutWiring , int stderrWiring , int flags , void * handleHolder , void * errorHolder ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_terminate: aHandle [

	^ self ffiCall: #( int sp_terminate #( void * aHandle ) )
]

{ #category : 'private - ffi' }
SPLibrary >> sp_write: aHandle bytes: aByteArray count: aSize [

	^ self ffiCall: #( int sp_write #( void * aHandle , void * aByteArray , int aSize ) )
]

{ #category : 'shim' }
SPLibrary >> spawn: aCommand environment: anEnvironment [
	"Answer the handle of the new Child Process. anEnvironment is its complete environment as 'NAME=value' strings, or nil for the one of the image."

	| arguments handleHolder errorHolder outcome |
	arguments := SPSpawnArguments command: aCommand environment: anEnvironment.
	handleHolder := self newPointerHolder.
	errorHolder := self newIntHolder.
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
		           out: handleHolder
		           osError: errorHolder ] ensure: [ arguments free ].
	outcome = self success ifFalse: [
		SPSpawnFailed signal: aCommand program , ': ' , (self messageOfOsError: (self intIn: errorHolder)) ].
	^ handleHolder pointerAtOffset: 0
]

{ #category : 'private' }
SPLibrary >> succeed: anOutcome on: aHandle [

	anOutcome = self success ifFalse: [ SPError signal: (self messageOfLastErrorOn: aHandle) ]
]

{ #category : 'private - constants' }
SPLibrary >> endOfStream [

	^ -2
]

{ #category : 'private - constants' }
SPLibrary >> success [

	^ 0
]

{ #category : 'shim' }
SPLibrary >> terminate: aHandle [

	self succeed: (self sp_terminate: aHandle) on: aHandle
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
	count := self sp_write: aHandle bytes: chunk count: chunk size.
	count >= 0 ifTrue: [ ^ count ].
	count = self wouldBlock ifTrue: [ ^ 0 ].
	^ SPBrokenPipe signal: (self messageOfLastErrorOn: aHandle)
]
