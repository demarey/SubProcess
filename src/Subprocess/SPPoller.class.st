"
I am the Poller: the single Pharo Process that services every live Child Process. The Shim never waits, so somebody has to come back regularly to move bytes and notice exits; that is me.

I run only while there are Child Processes to service. I come back quickly while they are active and more and more rarely while they are idle.
"
Class {
	#name : 'SPPoller',
	#superclass : 'Object',
	#instVars : [
		'children',
		'process',
		'mutex',
		'idleDelay'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPPoller class >> longestDelay [
	"milliseconds between two ticks when nothing happens"

	^ 50
]

{ #category : 'accessing' }
SPPoller class >> shortestDelay [
	"milliseconds between two ticks while Child Processes are active"

	^ 1
]

{ #category : 'removing' }
SPPoller >> abandonChildren [
	"Forget every Child Process without touching the Shim: their identifiers are no longer valid"

	| abandoned |
	abandoned := mutex critical: [ children copy ].
	mutex critical: [ children removeAll ].
	abandoned do: [ :each | each abandon ]
]

{ #category : 'adding' }
SPPoller >> add: aChildProcess [

	mutex critical: [ children add: aChildProcess ].
	self ensureRunning
]

{ #category : 'running' }
SPPoller >> ensureRunning [

	mutex critical: [
		self isRunning ifFalse: [
			process := [ self run ] forkAt: Processor lowIOPriority named: 'Subprocess poller' ] ]
]

{ #category : 'initialization' }
SPPoller >> initialize [

	super initialize.
	children := OrderedCollection new.
	mutex := Mutex new.
	idleDelay := self class shortestDelay
]

{ #category : 'testing' }
SPPoller >> isRunning [

	^ process isNotNil
]

{ #category : 'private' }
SPPoller >> pause [

	(Delay forMilliseconds: idleDelay) wait
]

{ #category : 'private' }
SPPoller >> paceAfter: progressed [
	"Come back at once after activity, back off while idle"

	idleDelay := progressed
		             ifTrue: [ self class shortestDelay ]
		             ifFalse: [ idleDelay * 2 min: self class longestDelay ]
]

{ #category : 'removing' }
SPPoller >> releaseChildren [
	"Give up every Child Process"

	(mutex critical: [ children copy ]) do: [ :each | each release ]
]

{ #category : 'private' }
SPPoller >> run [

	[ self stopIfIdle ] whileFalse: [
		self paceAfter: self tick.
		self pause ]
]

{ #category : 'private' }
SPPoller >> stopIfIdle [
	"Deciding to stop and forgetting my process must be one step, or a child added in between would never be serviced"

	^ mutex critical: [
		  children isEmpty
			  ifTrue: [ process := nil. true ]
			  ifFalse: [ false ] ]
]

{ #category : 'running' }
SPPoller >> tick [
	"Service every live Child Process once. Answer whether any of them made progress."

	| serviced progressed |
	serviced := mutex critical: [ children copy ].
	progressed := false.
	serviced do: [ :each |
		each service ifTrue: [ progressed := true ].
		each needsService ifFalse: [ mutex critical: [ children remove: each ifAbsent: [  ] ] ] ].
	^ progressed
]
