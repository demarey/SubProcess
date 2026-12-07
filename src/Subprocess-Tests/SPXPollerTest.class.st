"
I test the Poller running by itself, against a fake process backend.
"
Class {
	#name : 'SPXPollerTest',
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
SPXPollerTest >> setUp [

	super setUp.
	backend := SPXFakeBackend new.
	spawner := SPXSpawner backend: backend poller: SPXPoller new
]

{ #category : 'running' }
SPXPollerTest >> tearDown [

	spawner abandonChildren.
	super tearDown
]

{ #category : 'running' }
SPXPollerTest >> waitUntil: aBlock [
	"Answer whether aBlock came true within one second"

	| deadline |
	deadline := Time millisecondClockValue + 1000.
	[ aBlock value ] whileFalse: [
		Time millisecondClockValue > deadline ifTrue: [ ^ false ].
		(Delay forMilliseconds: 5) wait ].
	^ true
]

{ #category : 'tests' }
SPXPollerTest >> testDoesNotRunWithoutChildren [

	self deny: spawner poller isRunning
]

{ #category : 'tests' }
SPXPollerTest >> testServicesChildrenByItself [

	| child |
	child := (SPXCommand program: 'tool') spawnIn: spawner.
	self assert: spawner poller isRunning.
	backend lastChild exitWith: 6.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPXExitStatus exitCode: 6)
]

{ #category : 'tests' }
SPXPollerTest >> testStopsOnceEveryChildIsFinished [

	(SPXCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 0.
	self assert: (self waitUntil: [ spawner poller isRunning not ])
]

{ #category : 'tests' }
SPXPollerTest >> testRunsAgainForALaterChild [

	| child |
	(SPXCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 0.
	self assert: (self waitUntil: [ spawner poller isRunning not ]).
	child := (SPXCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 1.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPXExitStatus exitCode: 1)
]

{ #category : 'running' }
SPXPollerTest >> spawnWithASleepingPoller [
	"Answer a child whose Poller has serviced it once and now sleeps for three seconds, much longer than #waitUntil: waits"

	| child |
	spawner := SPXSpawner backend: backend poller: (SPXPoller pacedBetween: 3 seconds and: 3 seconds).
	child := (SPXCommand program: 'tool') spawnIn: spawner.
	(Delay forMilliseconds: 50) wait.
	^ child
]

{ #category : 'tests - waking' }
SPXPollerTest >> testANewChildIsServicedWithoutWaitingForTheNextTick [

	self spawnWithASleepingPoller.
	(SPXCommand program: 'tool') spawnIn: spawner.
	self assert: (self waitUntil: [ backend lastChild exitPollCount > 0 ])
]

{ #category : 'tests - waking' }
SPXPollerTest >> testAWriteIsSentWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	[ child stdin nextPutAll: #[ 1 2 3 ] ] fork.
	self assert: (self waitUntil: [ backend lastChild received = #[ 1 2 3 ] ])
]

{ #category : 'tests - waking' }
SPXPollerTest >> testStdinIsClosedWithoutWaitingForTheNextTick [

	| child |
	child := self spawnWithASleepingPoller.
	child stdin close.
	self assert: (self waitUntil: [ backend lastChild hasStdinClosed ])
]

{ #category : 'tests' }
SPXPollerTest >> testStartsAgainWhenItsProcessWasTerminated [
	"Somebody may terminate it from a process browser or a debugger, and Pharo's test runner terminates the processes a test forked"

	| first child |
	first := (SPXCommand program: 'tool') spawnIn: spawner.
	(spawner poller instVarNamed: #process) terminate.
	self deny: spawner poller isRunning.
	child := (SPXCommand program: 'tool') spawnIn: spawner.
	backend lastChild exitWith: 7.
	self assert: (child waitForExitFor: 2 seconds) equals: (SPXExitStatus exitCode: 7)
]
