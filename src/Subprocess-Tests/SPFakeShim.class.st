"
I stand in for the Shim in tests: I spawn SPFakeChild objects instead of operating-system processes, so a test can script exactly what a Child Process does and when.

Like the real Shim I keep nothing about a child: the identifiers I hand out are the fake child itself and an SPFakeStream per piped Stream. Unlike the real Shim, a fake child signals an error when it is used in a way the real one forbids — asked for its exit again, signalled after its exit, read after close — so every test also checks those rules.
"
Class {
	#name : 'SPFakeShim',
	#superclass : 'Object',
	#instVars : [
		'children',
		'spawnFailure'
	],
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'shim' }
SPFakeShim >> close: aFakeStream [
	"Answer whether it is closed now"

	^ aFakeStream child close: aFakeStream number
]

{ #category : 'shim' }
SPFakeShim >> closeNow: aFakeStream [

	aFakeStream child closeNow: aFakeStream number
]

{ #category : 'shim' }
SPFakeShim >> exitStatusOf: aFakeChild [

	^ aFakeChild reportExit
]

{ #category : 'scripting' }
SPFakeShim >> failSpawningWith: aMessage [

	spawnFailure := aMessage
]

{ #category : 'shim' }
SPFakeShim >> forget: aFakeChild [

	aFakeChild beForgotten
]

{ #category : 'initialization' }
SPFakeShim >> initialize [

	super initialize.
	children := OrderedCollection new
]

{ #category : 'shim' }
SPFakeShim >> kill: aFakeChild [

	aFakeChild receiveStopRequest: #kill
]

{ #category : 'scripting' }
SPFakeShim >> lastChild [

	^ children last
]

{ #category : 'shim' }
SPFakeShim >> pidOf: aFakeChild [

	^ aFakeChild pid
]

{ #category : 'shim' }
SPFakeShim >> read: aFakeStream [

	^ aFakeStream child read: aFakeStream number
]

{ #category : 'shim' }
SPFakeShim >> release: aFakeChild [

	aFakeChild beReleased
]

{ #category : 'shim' }
SPFakeShim >> signal: aNumber to: aFakeChild [

	aFakeChild receiveStopRequest: aNumber
]

{ #category : 'shim' }
SPFakeShim >> spawn: aCommand environment: anEnvironment [

	spawnFailure ifNotNil: [ SPSpawnFailed signal: spawnFailure ].
	^ (children add: (SPFakeChild command: aCommand environment: anEnvironment)) identifiers
]

{ #category : 'shim' }
SPFakeShim >> terminate: aFakeChild [

	aFakeChild receiveStopRequest: #terminate
]

{ #category : 'shim' }
SPFakeShim >> write: bytes startingAt: anIndex to: aFakeStream [

	^ aFakeStream child accept: (bytes allButFirst: anIndex - 1)
]
