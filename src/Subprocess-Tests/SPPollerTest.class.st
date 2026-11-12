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
	"Answer whether aBlock came true within two seconds"

	200 timesRepeat: [
		aBlock value ifTrue: [ ^ true ].
		(Delay forMilliseconds: 10) wait ].
	^ aBlock value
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
