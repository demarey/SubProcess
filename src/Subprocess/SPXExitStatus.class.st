"
I am an Exit Status: how a Child Process ended. It either exited with an exit code, or was terminated by a signal (never the case on Windows).

I am an immutable value object.
"
Class {
	#name : 'SPXExitStatus',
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
SPXExitStatus class >> exitCode: anInteger [

	^ self new setExitCode: anInteger terminationSignal: nil
]

{ #category : 'instance creation' }
SPXExitStatus class >> terminationSignal: anInteger [

	^ self new setExitCode: nil terminationSignal: anInteger
]

{ #category : 'comparing' }
SPXExitStatus >> = anObject [

	^ self class = anObject class and: [
		  exitCode = anObject exitCode and: [ terminationSignal = anObject terminationSignal ] ]
]

{ #category : 'accessing' }
SPXExitStatus >> exitCode [
	"nil when I was terminated by a signal"

	^ exitCode
]

{ #category : 'comparing' }
SPXExitStatus >> hash [

	^ exitCode hash bitXor: terminationSignal hash
]

{ #category : 'testing' }
SPXExitStatus >> isSuccess [

	^ exitCode = 0
]

{ #category : 'printing' }
SPXExitStatus >> printOn: aStream [

	self wasTerminatedBySignal
		ifTrue: [ aStream << 'terminated by signal ' << terminationSignal printString ]
		ifFalse: [ aStream << 'exit code ' << exitCode printString ]
]

{ #category : 'initialization' }
SPXExitStatus >> setExitCode: aCode terminationSignal: aSignal [

	exitCode := aCode.
	terminationSignal := aSignal
]

{ #category : 'accessing' }
SPXExitStatus >> terminationSignal [
	"nil when I exited by myself"

	^ terminationSignal
]

{ #category : 'testing' }
SPXExitStatus >> wasTerminatedBySignal [

	^ terminationSignal isNotNil
]
