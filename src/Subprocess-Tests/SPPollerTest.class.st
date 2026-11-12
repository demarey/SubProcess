"
I test the Poller running by itself, against a fake process backend.
"
Class {
	#name : 'SPPollerTest',
	#superclass : 'TestCase',
	#instVars : [
		'backend',
		'spawner'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPPollerTest >> setUp [

	super setUp.
	backend := SPFakeBackend new.
	spawner := SPSpawner backend: backend poller: SPPoller new
]

{ #category : 'running' }
SPPollerTest >> tearDown [

	spawner abandonChildren.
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

	self deny: spawner poller isRunning
]

{ #category : 'tests' }
SPPollerTest >> testServicesChildrenByItself [

	| child |
	child := (SPCommand program: 'tool') spawnIn: spawner.
	self assert: spawner poller isRunning.
	backend lastChild exitWith: 6.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPExitStatus exitCode: 6)
]

{ #category : 'tests' }
SPPollerTest >> testStopsOnceEveryChildIsFinished [

	(SPCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 0.
	self assert: (self waitUntil: [ spawner poller isRunning not ])
]

{ #category : 'tests' }
SPPollerTest >> testRunsAgainForALaterChild [

	| child |
	(SPCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 0.
	self assert: (self waitUntil: [ spawner poller isRunning not ]).
	child := (SPCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 1.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPExitStatus exitCode: 1)
]

{ #category : 'running' }
SPPollerTest >> spawnWithASleepingPoller [
	"Answer a child whose Poller has serviced it once and now sleeps for three seconds, much longer than #waitUntil: waits"

	| child |
	spawner := SPSpawner backend: backend poller: (SPPoller pacedBetween: 3 seconds and: 3 seconds).
	child := (SPCommand program: 'tool') spawnIn: spawner.
	(Delay forMilliseconds: 50) wait.
	^ child
]

{ #category : 'tests - waking' }
SPPollerTest >> testANewChildIsServicedWithoutWaitingForTheNextTick [

	self spawnWithASleepingPoller.
	(SPCommand program: 'tool') spawnIn: spawner.
	self assert: (self waitUntil: [ backend lastChild exitPollCount > 0 ])
]

{ #category : 'tests - waking' }
SPPollerTest >> testAWriteIsSentWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	[ child stdin nextPutAll: #[ 1 2 3 ] ] fork.
	self assert: (self waitUntil: [ backend lastChild received = #[ 1 2 3 ] ])
]

{ #category : 'tests - waking' }
SPPollerTest >> testStdinIsClosedWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	child stdin close.
	self assert: (self waitUntil: [ backend lastChild hasStdinClosed ])
]
