"
I test the Poller running by itself, against a fake Shim.
"
Class {
	#name : 'SPPollerTest',
	#superclass : 'TestCase',
	#instVars : [
		'shim',
		'system'
	],
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'running' }
SPPollerTest >> setUp [

	super setUp.
	shim := SPFakeShim new.
	system := SPSystem shim: shim poller: SPPoller new
]

{ #category : 'running' }
SPPollerTest >> tearDown [

	system abandonChildren.
	super tearDown
]

{ #category : 'running' }
SPPollerTest >> waitUntil: aBlock [
	"Answer whether aBlock came true within one second"

	| deadline |
	deadline := Time millisecondClockValue + 1000.
	[ aBlock value ] whileFalse: [
		Time millisecondClockValue > deadline ifTrue: [ ^ false ].
		(Delay forMilliseconds: 5) wait ].
	^ true
]

{ #category : 'tests' }
SPPollerTest >> testDoesNotRunWithoutChildren [

	self deny: system poller isRunning
]

{ #category : 'tests' }
SPPollerTest >> testServicesChildrenByItself [

	| child |
	child := (SPCommand program: 'tool') spawnIn: system.
	self assert: system poller isRunning.
	shim lastChild exitWith: 6.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPExitStatus exitCode: 6)
]

{ #category : 'tests' }
SPPollerTest >> testStopsOnceEveryChildIsFinished [

	(SPCommand program: 'tool') spawnIn: system.
	shim lastChild exitWith: 0.
	self assert: (self waitUntil: [ system poller isRunning not ])
]

{ #category : 'tests' }
SPPollerTest >> testRunsAgainForALaterChild [

	| child |
	(SPCommand program: 'tool') spawnIn: system.
	shim lastChild exitWith: 0.
	self assert: (self waitUntil: [ system poller isRunning not ]).
	child := (SPCommand program: 'tool') spawnIn: system.
	shim lastChild exitWith: 1.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPExitStatus exitCode: 1)
]

{ #category : 'running' }
SPPollerTest >> spawnWithASleepingPoller [
	"Answer a child whose Poller has serviced it once and now sleeps for three seconds, much longer than #waitUntil: waits"

	| child |
	system := SPSystem shim: shim poller: (SPPoller pacedBetween: 3 seconds and: 3 seconds).
	child := (SPCommand program: 'tool') spawnIn: system.
	(Delay forMilliseconds: 50) wait.
	^ child
]

{ #category : 'tests - waking' }
SPPollerTest >> testANewChildIsServicedWithoutWaitingForTheNextTick [

	self spawnWithASleepingPoller.
	(SPCommand program: 'tool') spawnIn: system.
	self assert: (self waitUntil: [ shim lastChild exitPollCount > 0 ])
]

{ #category : 'tests - waking' }
SPPollerTest >> testAWriteIsSentWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	[ child stdin nextPutAll: #[ 1 2 3 ] ] fork.
	self assert: (self waitUntil: [ shim lastChild received = #[ 1 2 3 ] ])
]

{ #category : 'tests - waking' }
SPPollerTest >> testStdinIsClosedWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	child stdin close.
	self assert: (self waitUntil: [ shim lastChild hasStdinClosed ])
]
