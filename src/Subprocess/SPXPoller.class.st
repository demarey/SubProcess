"
I am the Poller: the single Pharo Process that services every live Child Process. The Shim never waits, so somebody has to come back regularly to move bytes and notice exits; that is me.

I run only while there are Child Processes to service. I come back quickly while they are active and more and more rarely while they are idle.
"
Class {
	#name : 'SPXPoller',
	#superclass : 'Object',
	#instVars : [
		'children',
		'process',
		'mutex',
		'idleDelay',
		'shortestDelay',
		'longestDelay',
		'wakeUp',
		'session'
	],
	#category : 'Subprocess-Servicing',
	#package : 'Subprocess',
	#tag : 'Servicing'
}

{ #category : 'accessing' }
SPXPoller class >> longestDelay [
	"milliseconds between two ticks when nothing happens"

	^ 50
]

{ #category : 'accessing' }
SPXPoller class >> shortestDelay [
	"milliseconds between two ticks while Child Processes are active"

	^ 1
]

{ #category : 'removing' }
SPXPoller >> abandonChildren [
	"Forget every Child Process without touching the Shim: their identifiers are no longer valid. Taking them and emptying the list must be one step, or a child added in between would be dropped without being abandoned."

	| abandoned |
	abandoned := mutex critical: [
		             | taken |
		             taken := children copy.
		             children removeAll.
		             taken ].
	abandoned do: [ :each | each abandon ]
]

{ #category : 'adding' }
SPXPoller >> add: aChildProcess [

	mutex critical: [ children add: aChildProcess ].
	self ensureRunning.
	self wake
]

{ #category : 'running' }
SPXPoller >> ensureRunning [

	mutex critical: [
		self isRunning ifFalse: [
			process := [ self run ] forkAt: Processor lowIOPriority named: 'Subprocess poller' ] ]
]

{ #category : 'initialization' }
SPXPoller >> initialize [

	super initialize.
	children := OrderedCollection new.
	mutex := Mutex new.
	wakeUp := Semaphore new.
	session := self currentSession.
	self setShortestDelay: self class shortestDelay longestDelay: self class longestDelay
]

{ #category : 'testing' }
SPXPoller >> isRunning [
	"My process may have been terminated from outside, by a process browser, a debugger or a test runner. I must then start again, or no child would ever be serviced."

	^ process isNotNil and: [ process isTerminated not ]
]

{ #category : 'private' }
SPXPoller >> pause [
	"Sleep until the next tick is due, or until somebody has work for me. Wake-ups that arrived together are answered by one tick."

	wakeUp waitTimeoutMilliseconds: idleDelay.
	wakeUp consumeAllSignals
]

{ #category : 'private' }
SPXPoller >> paceAfter: progressed [
	"Come back at once after activity, back off while idle"

	idleDelay := progressed
		             ifTrue: [ shortestDelay ]
		             ifFalse: [ idleDelay * 2 min: longestDelay ]
]

{ #category : 'removing' }
SPXPoller >> releaseChildren [
	"Give up every Child Process"

	(mutex critical: [ children copy ]) do: [ :each | each release ]
]

{ #category : 'private' }
SPXPoller >> run [

	[ self stopIfIdle ] whileFalse: [
		self paceAfter: self tick.
		self pause ]
]

{ #category : 'private' }
SPXPoller >> stopIfIdle [
	"Deciding to stop and forgetting my process must be one step, or a child added in between would never be serviced"

	^ mutex critical: [
		  children isEmpty
			  ifTrue: [ process := nil. true ]
			  ifFalse: [ false ] ]
]

{ #category : 'running' }
SPXPoller >> tick [
	"Service every live Child Process once. Answer whether any of them made progress."

	| serviced progressed |
	self abandonChildrenOfAnEarlierSession.
	serviced := mutex critical: [ children copy ].
	progressed := false.
	serviced do: [ :each |
		(self service: each) ifTrue: [ progressed := true ].
		each needsService ifFalse: [ mutex critical: [ children remove: each ifAbsent: [  ] ] ] ].
	^ progressed
]

{ #category : 'instance creation' }
SPXPoller class >> pacedBetween: aDuration and: aLongerDuration [
	"A Poller that sleeps aDuration between two ticks while Child Processes are active, and up to aLongerDuration while nothing happens"

	^ self new setShortestDelay: aDuration asMilliSeconds longestDelay: aLongerDuration asMilliSeconds
]

{ #category : 'initialization' }
SPXPoller >> setShortestDelay: milliseconds longestDelay: moreMilliseconds [

	shortestDelay := milliseconds.
	longestDelay := moreMilliseconds.
	idleDelay := shortestDelay
]

{ #category : 'running' }
SPXPoller >> wake [
	"There is something to do for a Child Process right now: do not sleep until the next tick is due. What a Child Process does by itself I only notice on a tick; what the image asks of it need not wait."

	wakeUp signal
]

{ #category : 'private' }
SPXPoller >> abandonChildrenOfAnEarlierSession [
	"My Pharo Process survives the image being saved and restarted, and may tick before anything else notices. The identifiers of my children then belong to another operating-system process: never hand them to the Shim."

	session == self currentSession ifTrue: [ ^ self ].
	session := self currentSession.
	self abandonChildren
]

{ #category : 'private' }
SPXPoller >> currentSession [

	^ Smalltalk session
]

{ #category : 'private' }
SPXPoller >> service: aChildProcess [
	"Answer whether it made progress. An error with one Child Process must not stop me for the others: that child is given up, the others carry on."

	^ [ aChildProcess service ]
		  on: Error
		  do: [ :error |
			  aChildProcess abandonBecause: error.
			  true ]
]
