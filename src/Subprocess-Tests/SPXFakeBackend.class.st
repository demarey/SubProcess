"
I am the process backend of the tests, in place of SPXSubprocessLibrary and the Shim behind it: I spawn SPXFakeChild objects instead of operating-system processes, so a test can script exactly what a Child Process does and when.

Like the real Shim I keep nothing about a child: the identifiers I hand out are the fake child itself and an SPXFakeStream per piped Stream. Unlike the real Shim, a fake child signals an error when it is used in a way the real one forbids — asked for its exit again, signalled after its exit, read after close — so every test also checks those rules.
"
Class {
	#name : 'SPXFakeBackend',
	#superclass : 'Object',
	#instVars : [
		'children',
		'spawnFailure'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'process backend' }
SPXFakeBackend >> close: aFakeStream [
	"Answer whether it is closed now"

	^ aFakeStream child close: aFakeStream number
]

{ #category : 'process backend' }
SPXFakeBackend >> closeNow: aFakeStream [

	aFakeStream child closeNow: aFakeStream number
]

{ #category : 'process backend' }
SPXFakeBackend >> exitStatusOf: aFakeChild [

	^ aFakeChild reportExit
]

{ #category : 'scripting' }
SPXFakeBackend >> failSpawningWith: aMessage [

	spawnFailure := aMessage
]

{ #category : 'process backend' }
SPXFakeBackend >> forget: aFakeChild [

	aFakeChild beForgotten
]

{ #category : 'testing' }
SPXFakeBackend >> hasNoChildren [

	^ children isEmpty
]

{ #category : 'initialization' }
SPXFakeBackend >> initialize [

	super initialize.
	children := OrderedCollection new
]

{ #category : 'process backend' }
SPXFakeBackend >> kill: aFakeChild [

	aFakeChild receiveStopRequest: #kill
]

{ #category : 'scripting' }
SPXFakeBackend >> lastChild [

	^ children last
]

{ #category : 'process backend' }
SPXFakeBackend >> pidOf: aFakeChild [

	^ aFakeChild pid
]

{ #category : 'process backend' }
SPXFakeBackend >> read: aFakeStream [

	^ aFakeStream child read: aFakeStream number
]

{ #category : 'process backend' }
SPXFakeBackend >> release: aFakeChild [

	aFakeChild beReleased
]

{ #category : 'process backend' }
SPXFakeBackend >> signal: aNumber to: aFakeChild [

	aFakeChild receiveStopRequest: aNumber
]

{ #category : 'process backend' }
SPXFakeBackend >> spawn: aCommand environment: anEnvironment [

	spawnFailure ifNotNil: [ SPXSpawnFailed signal: spawnFailure ].
	^ (children add: (SPXFakeChild command: aCommand environment: anEnvironment)) identifiers
]

{ #category : 'process backend' }
SPXFakeBackend >> terminate: aFakeChild [

	aFakeChild receiveStopRequest: #terminate
]

{ #category : 'process backend' }
SPXFakeBackend >> write: bytes startingAt: anIndex to: aFakeStream [

	^ aFakeStream child accept: (bytes allButFirst: anIndex - 1)
]
