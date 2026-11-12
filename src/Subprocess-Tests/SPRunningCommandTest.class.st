"
I test running a Command to its end, against a fake Shim.
"
Class {
	#name : 'SPRunningCommandTest',
	#superclass : 'TestCase',
	#instVars : [
		'shim',
		'system',
		'outcome'
	],
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'running' }
SPRunningCommandTest >> command [

	^ SPCommand program: 'tool'
]

{ #category : 'running' }
SPRunningCommandTest >> inBackground: aBlock [
	"Evaluate aBlock in a Pharo Process of its own, which runs at once as far as it can. Remember what it answers or signals."

	[ outcome := aBlock on: SPError do: [ :error | error ] ] forkAt: Processor userInterruptPriority
]

{ #category : 'running' }
SPRunningCommandTest >> setUp [

	super setUp.
	shim := SPFakeShim new.
	system := SPSystem shim: shim poller: SPSteppedPoller new
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunAnswersTheResultOnceTheChildEnded [

	self inBackground: [ self command runIn: system ].
	self assert: outcome isNil.
	shim lastChild writeStdout: 'done' asByteArray; exitWith: 0.
	system poller tick.
	self assert: outcome isSuccess.
	self assert: outcome stdoutString equals: 'done'
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunGivesTheChildNoInput [

	self inBackground: [ self command runIn: system ].
	system poller tick.
	self assert: shim lastChild hasStdinClosed
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunDoesNotSignalANonZeroExit [

	self inBackground: [ self command runIn: system ].
	shim lastChild exitWith: 2.
	system poller tick.
	self assert: outcome exitStatus equals: (SPExitStatus exitCode: 2)
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunCheckedSignalsANonZeroExitWithItsResult [

	self inBackground: [ self command runCheckedIn: system ].
	shim lastChild writeStderr: 'bad' asByteArray; exitWith: 2.
	system poller tick.
	self assert: outcome class equals: SPNonZeroExit.
	self assert: outcome result stderrString equals: 'bad'.
	self assert: (outcome messageText includesSubstring: 'exit code 2')
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunCheckedAnswersTheResultOfASuccessfulChild [

	self inBackground: [ self command runCheckedIn: system ].
	shim lastChild exitWith: 0.
	system poller tick.
	self assert: outcome isSuccess
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunWithTimeoutAnswersTheResultOfAChildThatEndsInTime [

	self inBackground: [ self command runWithTimeout: 5 seconds in: system ].
	shim lastChild exitWith: 0.
	system poller tick.
	self assert: outcome isSuccess
]

{ #category : 'tests' }
SPRunningCommandTest >> testRunWithTimeoutKillsAChildThatTakesTooLong [

	| finished |
	finished := Semaphore new.
	[
	outcome := [ self command runWithTimeout: 20 milliSeconds in: system ]
		           on: SPTimeout
		           do: [ :timeout | timeout ].
	finished signal ] forkAt: Processor userInterruptPriority.
	shim lastChild writeStdout: 'so far' asByteArray.
	system poller tick.
	self deny: (finished waitTimeoutMilliseconds: 2000).
	self assert: outcome class equals: SPTimeout.
	self assert: shim lastChild stopRequests equals: #( #kill ).
	self assert: outcome stdout equals: 'so far' asByteArray
]
