"
I spawn Commands. I bring together what that needs: a process backend, the Poller and the environment variables of the image. The default instance uses the real backend, SubProcessLibrary; tests build their own around SPFakeBackend.
"
Class {
	#name : 'SPSpawner',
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
SPSpawner class >> default [

	^ Default ifNil: [
		  SubProcessLibrary uniqueInstance ensureCompatible.
		  Default := self backend: SubProcessLibrary uniqueInstance poller: SPPoller new ]
]

{ #category : 'class initialization' }
SPSpawner class >> initialize [

	SessionManager default registerUserClassNamed: self name
]

{ #category : 'instance creation' }
SPSpawner class >> backend: aProcessBackend poller: aPoller [

	^ self new setBackend: aProcessBackend poller: aPoller
]

{ #category : 'system startup' }
SPSpawner class >> startUp: isImageStarting [
	"Child Processes spawned before the image was saved belong to another operating-system process"

	isImageStarting ifFalse: [ ^ self ].
	Default ifNotNil: [ :spawner | spawner abandonChildren ].
	Default := nil.
	SubProcessLibrary uniqueInstance sessionStarted
]

{ #category : 'spawning' }
SPSpawner >> abandonChildren [

	poller abandonChildren
]

{ #category : 'accessing' }
SPSpawner >> environmentVariables [

	^ environmentVariables ifNil: [ OSEnvironment current asDictionary ]
]

{ #category : 'accessing' }
SPSpawner >> environmentVariables: aDictionary [

	environmentVariables := aDictionary
]

{ #category : 'accessing' }
SPSpawner >> poller [

	^ poller
]

{ #category : 'spawning' }
SPSpawner >> releaseChildren [
	"Give up every Child Process spawned in me that is still attached"

	poller releaseChildren
]

{ #category : 'initialization' }
SPSpawner >> setBackend: aProcessBackend poller: aPoller [

	backend := aProcessBackend.
	poller := aPoller
]

{ #category : 'accessing' }
SPSpawner >> backend [

	^ backend
]

{ #category : 'spawning' }
SPSpawner >> spawn: aCommand [

	| identifiers child |
	identifiers := backend spawn: aCommand environment: (aCommand environmentFrom: self environmentVariables).
	child := SPChildProcess identifiers: identifiers backend: backend poller: poller.
	poller add: child.
	^ child
]
