"
I spawn Commands. I bring together what that needs: a process backend, the Poller and the environment variables of the image. The default instance uses the real backend, SPXSubprocessLibrary; tests build their own around SPXFakeBackend.
"
Class {
	#name : 'SPXSpawner',
	#superclass : 'Object',
	#instVars : [
		'backend',
		'poller',
		'environmentVariables'
	],
	#classVars : [
		'Default'
	],
	#category : 'Subprocess-Servicing',
	#package : 'Subprocess',
	#tag : 'Servicing'
}

{ #category : 'accessing' }
SPXSpawner class >> default [

	^ Default ifNil: [
		  SPXSubprocessLibrary uniqueInstance ensureCompatible.
		  Default := self backend: SPXSubprocessLibrary uniqueInstance poller: SPXPoller new ]
]

{ #category : 'class initialization' }
SPXSpawner class >> initialize [

	SessionManager default registerUserClassNamed: self name
]

{ #category : 'class initialization' }
SPXSpawner class >> unload [
	"Sent when I am removed. My registration would otherwise outlive me and fail every start of the image."

	SessionManager default unregisterClassNamed: self name
]

{ #category : 'instance creation' }
SPXSpawner class >> backend: aProcessBackend poller: aPoller [

	^ self new setBackend: aProcessBackend poller: aPoller
]

{ #category : 'system startup' }
SPXSpawner class >> startUp: isImageStarting [
	"Child Processes spawned before the image was saved belong to another operating-system process"

	isImageStarting ifFalse: [ ^ self ].
	Default ifNotNil: [ :spawner | spawner abandonChildren ].
	Default := nil.
	SPXSubprocessLibrary uniqueInstance sessionStarted
]

{ #category : 'spawning' }
SPXSpawner >> abandonChildren [

	poller abandonChildren
]

{ #category : 'accessing' }
SPXSpawner >> environmentVariables [

	^ environmentVariables ifNil: [ OSEnvironment current asDictionary ]
]

{ #category : 'accessing' }
SPXSpawner >> environmentVariables: aDictionary [

	environmentVariables := aDictionary
]

{ #category : 'accessing' }
SPXSpawner >> poller [

	^ poller
]

{ #category : 'spawning' }
SPXSpawner >> releaseChildren [
	"Give up every Child Process spawned in me that is still attached"

	poller releaseChildren
]

{ #category : 'initialization' }
SPXSpawner >> setBackend: aProcessBackend poller: aPoller [

	backend := aProcessBackend.
	poller := aPoller
]

{ #category : 'accessing' }
SPXSpawner >> backend [

	^ backend
]

{ #category : 'spawning' }
SPXSpawner >> spawn: aCommand [

	| identifiers child |
	identifiers := backend spawn: aCommand environment: (aCommand environmentFrom: self environmentVariables).
	child := SPXChildProcess identifiers: identifiers backend: backend poller: poller.
	poller add: child.
	^ child
]
