"
I bring together what spawning needs: the Shim, the Poller and the environment variables of the image. Commands are spawned in me; the default instance is the real thing, tests build their own around a fake Shim.
"
Class {
	#name : 'SPSystem',
	#superclass : 'Object',
	#instVars : [
		'shim',
		'poller',
		'environmentVariables'
	],
	#classVars : [
		'Default'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPSystem class >> default [

	^ Default ifNil: [
		  SPLibrary uniqueInstance ensureCompatible.
		  Default := self shim: SPLibrary uniqueInstance poller: SPPoller new ]
]

{ #category : 'class initialization' }
SPSystem class >> initialize [

	SessionManager default registerUserClassNamed: self name
]

{ #category : 'instance creation' }
SPSystem class >> shim: aShim poller: aPoller [

	^ self new setShim: aShim poller: aPoller
]

{ #category : 'system startup' }
SPSystem class >> startUp: isImageStarting [
	"Child Processes spawned before the image was saved belong to another operating-system process"

	isImageStarting ifFalse: [ ^ self ].
	Default ifNotNil: [ :system | system abandonChildren ].
	Default := nil.
	SPLibrary uniqueInstance sessionStarted
]

{ #category : 'spawning' }
SPSystem >> abandonChildren [

	poller abandonChildren
]

{ #category : 'accessing' }
SPSystem >> environmentVariables [

	^ environmentVariables ifNil: [ OSEnvironment current asDictionary ]
]

{ #category : 'accessing' }
SPSystem >> environmentVariables: aDictionary [

	environmentVariables := aDictionary
]

{ #category : 'accessing' }
SPSystem >> poller [

	^ poller
]

{ #category : 'spawning' }
SPSystem >> releaseChildren [
	"Give up every Child Process spawned in me that is still attached"

	poller releaseChildren
]

{ #category : 'initialization' }
SPSystem >> setShim: aShim poller: aPoller [

	shim := aShim.
	poller := aPoller
]

{ #category : 'accessing' }
SPSystem >> shim [

	^ shim
]

{ #category : 'spawning' }
SPSystem >> spawn: aCommand [

	| identifiers child |
	identifiers := shim spawn: aCommand environment: (aCommand environmentFrom: self environmentVariables).
	child := SPChildProcess identifiers: identifiers shim: shim poller: poller.
	poller add: child.
	^ child
]
