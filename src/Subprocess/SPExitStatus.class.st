"
I am an Exit Status: how a Child Process ended. It either exited with an exit code, or was terminated by a signal (never the case on Windows).

I am an immutable value object.
"
Class {
	#name : 'SPExitStatus',
	#superclass : 'Object',
	#instVars : [
		'exitCode',
		'terminationSignal'
	],
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPExitStatus class >> exitCode: anInteger [

	^ self new setExitCode: anInteger terminationSignal: nil
]

{ #category : 'instance creation' }
SPExitStatus class >> terminationSignal: anInteger [

	^ self new setExitCode: nil terminationSignal: anInteger
]

{ #category : 'comparing' }
SPExitStatus >> = anObject [

	^ self class = anObject class and: [
		  exitCode = anObject exitCode and: [ terminationSignal = anObject terminationSignal ] ]
]

{ #category : 'accessing' }
SPExitStatus >> exitCode [
	"nil when I was terminated by a signal"

	^ exitCode
]

{ #category : 'comparing' }
SPExitStatus >> hash [

	^ exitCode hash bitXor: terminationSignal hash
]

{ #category : 'testing' }
SPExitStatus >> isSuccess [

	^ exitCode = 0
]

{ #category : 'printing' }
SPExitStatus >> printOn: aStream [

	self wasTerminatedBySignal
		ifTrue: [ aStream << 'terminated by signal ' << terminationSignal printString ]
		ifFalse: [ aStream << 'exit code ' << exitCode printString ]
]

{ #category : 'initialization' }
SPExitStatus >> setExitCode: aCode terminationSignal: aSignal [

	exitCode := aCode.
	terminationSignal := aSignal
]

{ #category : 'accessing' }
SPExitStatus >> terminationSignal [
	"nil when I exited by myself"

	^ terminationSignal
]

{ #category : 'testing' }
SPExitStatus >> wasTerminatedBySignal [

	^ terminationSignal isNotNil
]
