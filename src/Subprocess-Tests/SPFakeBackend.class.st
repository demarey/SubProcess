"
I am the process backend of the tests, in place of SubProcessLibrary and the Shim behind it: I spawn SPFakeChild objects instead of operating-system processes, so a test can script exactly what a Child Process does and when.

Like the real Shim I keep nothing about a child: the identifiers I hand out are the fake child itself and an SPFakeStream per piped Stream. Unlike the real Shim, a fake child signals an error when it is used in a way the real one forbids — asked for its exit again, signalled after its exit, read after close — so every test also checks those rules.
"
Class {
	#name : 'SPFakeBackend',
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
SPFakeBackend >> close: aFakeStream [
	"Answer whether it is closed now"

	^ aFakeStream child close: aFakeStream number
]

{ #category : 'process backend' }
SPFakeBackend >> closeNow: aFakeStream [

	aFakeStream child closeNow: aFakeStream number
]

{ #category : 'process backend' }
SPFakeBackend >> exitStatusOf: aFakeChild [

	^ aFakeChild reportExit
]

{ #category : 'scripting' }
SPFakeBackend >> failSpawningWith: aMessage [

	spawnFailure := aMessage
]

{ #category : 'process backend' }
SPFakeBackend >> forget: aFakeChild [

	aFakeChild beForgotten
]

{ #category : 'initialization' }
SPFakeBackend >> initialize [

	super initialize.
	children := OrderedCollection new
]

{ #category : 'process backend' }
SPFakeBackend >> kill: aFakeChild [

	aFakeChild receiveStopRequest: #kill
]

{ #category : 'scripting' }
SPFakeBackend >> lastChild [

	^ children last
]

{ #category : 'process backend' }
SPFakeBackend >> pidOf: aFakeChild [

	^ aFakeChild pid
]

{ #category : 'process backend' }
SPFakeBackend >> read: aFakeStream [

	^ aFakeStream child read: aFakeStream number
]

{ #category : 'process backend' }
SPFakeBackend >> release: aFakeChild [

	aFakeChild beReleased
]

{ #category : 'process backend' }
SPFakeBackend >> signal: aNumber to: aFakeChild [

	aFakeChild receiveStopRequest: aNumber
]

{ #category : 'process backend' }
SPFakeBackend >> spawn: aCommand environment: anEnvironment [

	spawnFailure ifNotNil: [ SPSpawnFailed signal: spawnFailure ].
	^ (children add: (SPFakeChild command: aCommand environment: anEnvironment)) identifiers
]

{ #category : 'process backend' }
SPFakeBackend >> terminate: aFakeChild [

	aFakeChild receiveStopRequest: #terminate
]

{ #category : 'process backend' }
SPFakeBackend >> write: bytes startingAt: anIndex to: aFakeStream [

	^ aFakeStream child accept: (bytes allButFirst: anIndex - 1)
]
