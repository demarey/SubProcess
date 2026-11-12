"
I stand in for the Shim in tests: I spawn SPFakeChild objects instead of operating-system processes, so a test can script exactly what a Child Process does and when.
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
SPFakeShim >> closeStdin: aFakeChild [

	^ aFakeChild closeStdin
]

{ #category : 'shim' }
SPFakeShim >> exitStatusOf: aFakeChild [

	^ aFakeChild exitStatus
]

{ #category : 'scripting' }
SPFakeShim >> failSpawningWith: aMessage [

	spawnFailure := aMessage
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
SPFakeShim >> read: aStreamNumber of: aFakeChild [

	^ aFakeChild read: aStreamNumber
]

{ #category : 'shim' }
SPFakeShim >> release: aFakeChild [

	aFakeChild release
]

{ #category : 'shim' }
SPFakeShim >> signal: aNumber to: aFakeChild [

	aFakeChild receiveStopRequest: aNumber
]

{ #category : 'shim' }
SPFakeShim >> spawn: aCommand environment: anEnvironment [

	spawnFailure ifNotNil: [ SPSpawnFailed signal: spawnFailure ].
	^ children add: (SPFakeChild command: aCommand environment: anEnvironment)
]

{ #category : 'shim' }
SPFakeShim >> terminate: aFakeChild [

	aFakeChild receiveStopRequest: #terminate
]

{ #category : 'shim' }
SPFakeShim >> write: bytes startingAt: anIndex to: aFakeChild [

	^ aFakeChild accept: (bytes allButFirst: anIndex - 1)
]
