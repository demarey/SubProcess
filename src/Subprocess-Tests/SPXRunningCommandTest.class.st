"
I test running a Command to its end, against a fake process backend.
"
Class {
	#name : 'SPXRunningCommandTest',
	#superclass : 'TestCase',
	#instVars : [
		'backend',
		'spawner',
		'outcome'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPXRunningCommandTest >> command [

	^ SPXCommand program: 'tool'
]

{ #category : 'running' }
SPXRunningCommandTest >> inBackground: aBlock [
	"Evaluate aBlock in a Pharo Process of its own, which runs at once as far as it can. Remember what it answers or signals."

	[ outcome := aBlock on: SPXError do: [ :error | error ] ] forkAt: Processor userInterruptPriority
]

{ #category : 'running' }
SPXRunningCommandTest >> setUp [

	super setUp.
	backend := SPXFakeBackend new.
	spawner := SPXSpawner backend: backend poller: SPXSteppedPoller new
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunAnswersTheResultOnceTheChildEnded [

	self inBackground: [ self command runIn: spawner ].
	self assert: outcome isNil.
	backend lastChild writeStdout: 'done' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: outcome isSuccess.
	self assert: outcome stdoutString equals: 'done'
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunGivesTheChildNoInput [

	self inBackground: [ self command runIn: spawner ].
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunDoesNotSignalANonZeroExit [

	self inBackground: [ self command runIn: spawner ].
	backend lastChild exitWith: 2.
	spawner poller tick.
	self assert: outcome exitStatus equals: (SPXExitStatus exitCode: 2)
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunCheckedSignalsANonZeroExitWithItsResult [

	self inBackground: [ self command runCheckedIn: spawner ].
	backend lastChild writeStderr: 'bad' asByteArray; exitWith: 2.
	spawner poller tick.
	self assert: outcome class equals: SPXNonZeroExit.
	self assert: outcome result stderrString equals: 'bad'.
	self assert: (outcome messageText includesSubstring: 'exit code 2')
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunCheckedAnswersTheResultOfASuccessfulChild [

	self inBackground: [ self command runCheckedIn: spawner ].
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: outcome isSuccess
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunWithTimeoutAnswersTheResultOfAChildThatEndsInTime [

	self inBackground: [ self command runWithTimeout: 5 seconds in: spawner ].
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: outcome isSuccess
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunWithTimeoutKillsAChildThatTakesTooLong [

	| finished |
	finished := Semaphore new.
	[
	outcome := [ self command runWithTimeout: 20 milliSeconds in: spawner ]
		           on: SPXTimeout
		           do: [ :timeout | timeout ].
	finished signal ] forkAt: Processor userInterruptPriority.
	backend lastChild writeStdout: 'so far' asByteArray.
	spawner poller tick.
	self deny: (finished waitTimeoutMilliseconds: 2000).
	self assert: outcome class equals: SPXTimeout.
	self assert: backend lastChild stopRequests equals: #( #kill ).
	self assert: outcome stdout equals: 'so far' asByteArray
]

{ #category : 'tests' }
SPXRunningCommandTest >> testRunWithTimeoutDoesNotWaitLongerForAnOutputThatOutlastsTheChild [
	"As when the child left a background process behind that holds its stdout"

	| finished |
	finished := Semaphore new.
	[
	outcome := [ self command runWithTimeout: 100 milliSeconds in: spawner ]
		           on: SPXTimeout
		           do: [ :timeout | timeout ].
	finished signal ] forkAt: Processor userInterruptPriority.
	backend lastChild writeStdout: 'so far' asByteArray; endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick.
	self deny: (finished waitTimeoutMilliseconds: 2000).
	self assert: outcome class equals: SPXTimeout.
	self assert: outcome stdout equals: 'so far' asByteArray.
	self assert: backend lastChild stopRequests isEmpty
]

{ #category : 'tests' }
SPXRunningCommandTest >> testANumberIsRefusedAsATimeoutBeforeAnythingIsStarted [

	self
		should: [ self command runWithTimeout: 5 in: spawner ]
		raise: SPXError
		whoseDescriptionIncludes: '5 seconds'
		description: 'the error says what to write'.
	self assert: backend hasNoChildren
]

{ #category : 'tests - non-zero exit' }
SPXRunningCommandTest >> messageOfAFailureWithStderr: aString [
	"What runChecked says when the child writes aString to stderr and exits with code 2"

	self inBackground: [ self command runCheckedIn: spawner ].
	aString ifNotEmpty: [ backend lastChild writeStderr: aString utf8Encoded ].
	backend lastChild exitWith: 2.
	spawner poller tick.
	^ outcome messageText
]

{ #category : 'tests - non-zero exit' }
SPXRunningCommandTest >> testANonZeroExitSaysWhatTheChildWroteToStderr [

	self
		assert: (self messageOfAFailureWithStderr: 'file missing' , String crlf , 'giving up' , String crlf)
		equals: 'tool: exit code 2' , String lf , 'file missing' , String lf , 'giving up'
]

{ #category : 'tests - non-zero exit' }
SPXRunningCommandTest >> testANonZeroExitSaysOnlyTheLastLinesOfALongStderr [

	| lines shown |
	lines := (1 to: 100) collect: [ :each | 'line ' , each printString ].
	shown := lines last: SPXNonZeroExit shownStderrLines.
	self
		assert: (self messageOfAFailureWithStderr: (String lf join: lines))
		equals: 'tool: exit code 2' , String lf , (String lf join: shown)
]

{ #category : 'tests - non-zero exit' }
SPXRunningCommandTest >> testANonZeroExitWithoutStderrSaysOnlyTheExitStatus [

	self assert: (self messageOfAFailureWithStderr: '') equals: 'tool: exit code 2'.
	self assert: (self messageOfAFailureWithStderr: String lf) equals: 'tool: exit code 2'
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testTheInputOfACommandReachesTheChildWhoseStdinIsThenClosed [

	self inBackground: [ (self command input: 'héllo') runIn: spawner ].
	spawner poller tick; tick.
	self assert: backend lastChild received equals: 'héllo' utf8Encoded.
	self assert: backend lastChild hasStdinClosed.
	backend lastChild writeStdout: 'done' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: outcome stdoutString equals: 'done'
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testTheInputOfACommandCanBeBytes [

	| bytes command |
	bytes := #[ 0 255 10 ] copy.
	command := self command input: bytes.
	bytes at: 1 put: 99.
	command spawnIn: spawner.
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 0 255 10 ]
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testAChildThatDoesNotReadAllItsInputIsNoError [
	"As head does: it ends once it has what it wants"

	self inBackground: [ (self command input: 'more than it wants') runCheckedIn: spawner ].
	backend lastChild breakStdin; writeStdout: 'more' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: outcome stdoutString equals: 'more'
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testRunWithTimeoutDoesNotWaitLongerForAChildThatNeverReadsItsInput [

	| finished |
	finished := Semaphore new.
	[
	outcome := [ (self command input: 'ignored') runWithTimeout: 20 milliSeconds in: spawner ]
		           on: SPXTimeout
		           do: [ :timeout | timeout ].
	finished signal ] forkAt: Processor userInterruptPriority.
	backend lastChild acceptAtMost: 0.
	spawner poller tick.
	self deny: (finished waitTimeoutMilliseconds: 2000).
	self assert: outcome class equals: SPXTimeout.
	self assert: backend lastChild stopRequests equals: #( #kill )
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testSpawningACommandWithInputDoesNotWaitAndNothingMoreCanBeWritten [

	| child |
	child := (self command input: 'all of it') spawnIn: spawner.
	self assert: backend lastChild received isEmpty.
	self should: [ child stdin nextPutAllText: 'more' ] raise: SPXBrokenPipe.
	spawner poller tick; tick.
	self assert: backend lastChild received equals: 'all of it' asByteArray.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPXRunningCommandTest >> testTheLastSourceGivenForStdinIsUsed [

	| fromFile fromInput |
	fromFile := self command input: 'unused'; stdinFrom: '/data/in.txt'; yourself.
	fromFile spawnIn: spawner.
	spawner poller tick.
	self assert: backend lastChild received isEmpty.
	self assert: fromFile stdinWiring equals: (SPXStreamWiring file: '/data/in.txt').
	fromInput := self command stdinFrom: '/data/in.txt'; input: 'used'; yourself.
	fromInput spawnIn: spawner.
	spawner poller tick.
	self assert: backend lastChild received equals: 'used' asByteArray
]

{ #category : 'tests - checked with timeout' }
SPXRunningCommandTest >> testRunCheckedWithTimeoutKillsAChildThatTakesTooLong [

	| finished |
	finished := Semaphore new.
	[
	outcome := [ self command runCheckedWithTimeout: 20 milliSeconds in: spawner ]
		           on: SPXTimeout
		           do: [ :timeout | timeout ].
	finished signal ] forkAt: Processor userInterruptPriority.
	self deny: (finished waitTimeoutMilliseconds: 2000).
	self assert: outcome class equals: SPXTimeout.
	self assert: backend lastChild stopRequests equals: #( #kill )
]

{ #category : 'tests - checked with timeout' }
SPXRunningCommandTest >> testRunCheckedWithTimeoutSignalsANonZeroExitInTime [

	self inBackground: [ self command runCheckedWithTimeout: 5 seconds in: spawner ].
	backend lastChild exitWith: 2.
	spawner poller tick.
	self assert: outcome class equals: SPXNonZeroExit.
	self assert: outcome result exitStatus exitCode equals: 2
]

{ #category : 'tests - checked with timeout' }
SPXRunningCommandTest >> testRunCheckedWithTimeoutAnswersTheResultOfASuccessfulChild [

	self inBackground: [ self command runCheckedWithTimeout: 5 seconds in: spawner ].
	backend lastChild writeStdout: 'done' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: outcome stdoutString equals: 'done'
]

{ #category : 'private' }
SPXRunningCommandTest >> interrupt: aBlock [
	"Terminate the Pharo Process that evaluates aBlock while it waits"

	| waiting |
	waiting := aBlock forkAt: Processor userInterruptPriority.
	self deny: waiting isTerminated.
	waiting terminate
]

{ #category : 'tests - interrupted' }
SPXRunningCommandTest >> testAnInterruptedRunKillsTheChild [

	self interrupt: [ self command runIn: spawner ].
	self assert: backend lastChild stopRequests equals: #( #kill )
]

{ #category : 'tests - interrupted' }
SPXRunningCommandTest >> testAnInterruptedRunWithTimeoutKillsTheChild [

	self interrupt: [ self command runWithTimeout: 5 seconds in: spawner ].
	self assert: backend lastChild stopRequests equals: #( #kill )
]

{ #category : 'tests - interrupted' }
SPXRunningCommandTest >> testAnInterruptedWaitOnASpawnedChildLeavesItRunning [

	| child |
	child := self command spawnIn: spawner.
	self interrupt: [ child result ].
	self assert: backend lastChild stopRequests isEmpty
]

{ #category : 'tests - interrupted' }
SPXRunningCommandTest >> testARunWhoseChildIsLostSaysSo [
	"As after a restart of the image: there is nothing left to kill"

	self inBackground: [ self command runIn: spawner ].
	spawner abandonChildren.
	self assert: outcome class equals: SPXInvalidHandle.
	self assert: backend lastChild stopRequests isEmpty
]
