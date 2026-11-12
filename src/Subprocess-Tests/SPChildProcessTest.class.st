Class {
	#name : 'SPChildProcessTest',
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
SPChildProcessTest >> setUp [

	super setUp.
	backend := SPFakeBackend new.
	spawner := SPSpawner backend: backend poller: SPSteppedPoller new
]

{ #category : 'running' }
SPChildProcessTest >> spawn [

	^ (SPCommand program: 'tool') spawnIn: spawner
]

{ #category : 'tests - spawning' }
SPChildProcessTest >> testFailedSpawnIsSignalled [

	backend failSpawningWith: 'No such file or directory'.
	self
		should: [ self spawn ]
		raise: SPSpawnFailed
		whoseDescriptionIncludes: 'No such file or directory'
		description: 'the reason given by the operating system is kept'
]

{ #category : 'tests - spawning' }
SPChildProcessTest >> testSpawnHandsTheCommandAndItsEnvironmentToTheBackend [

	| command |
	spawner environmentVariables: { ('HOME' -> '/home/me') } asDictionary.
	command := (SPCommand program: 'tool') environmentAt: 'LANG' put: 'C'.
	command spawnIn: spawner.
	self assert: backend lastChild command identicalTo: command.
	self assert: backend lastChild environment asSet equals: #( 'HOME=/home/me' 'LANG=C' ) asSet
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testChildIsRunningUntilItsExitIsObserved [

	| child |
	child := self spawn.
	spawner poller tick.
	self assert: child isRunning.
	self assert: child exitStatus isNil.
	backend lastChild exitWith: 3.
	spawner poller tick.
	self deny: child isRunning.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 3)
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testWaitingForExitAnswersTheExitStatus [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: child waitForExit equals: (SPExitStatus exitCode: 0)
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testWaitingForExitResumesWhenTheChildEnds [

	| child waiter observed |
	child := self spawn.
	waiter := [ observed := child waitForExit ] forkAt: Processor userInterruptPriority.
	self assert: observed isNil.
	backend lastChild exitWith: 5.
	spawner poller tick.
	self assert: observed equals: (SPExitStatus exitCode: 5).
	self assert: waiter isTerminated
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testWaitingWithADeadlineAnswersNilWhileTheChildRuns [

	| child |
	child := self spawn.
	self assert: (child waitForExitFor: 5 milliSeconds) isNil.
	self assert: child isRunning
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testChildHasThePidGivenByTheBackend [

	self assert: self spawn pid equals: 4242
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputIsCollectedInTheBackground [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'ab' asByteArray; writeStdout: 'cd' asByteArray; writeStderr: 'oops' asByteArray.
	spawner poller tick.
	self assert: child stdout nextAvailable equals: 'abcd' asByteArray.
	self assert: child stderr nextAvailable equals: 'oops' asByteArray.
	self assert: child stdout nextAvailable equals: #[  ]
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputIsAtEndOnceItEndedAndWasRead [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'ab' asByteArray; exitWith: 0.
	self deny: child stdout atEnd.
	spawner poller tick.
	self deny: child stdout atEnd.
	child stdout nextAvailable.
	self assert: child stdout atEnd
]

{ #category : 'tests - output' }
SPChildProcessTest >> testReadingUpToEndWaitsForTheEndOfTheStream [

	| child read |
	child := self spawn.
	[ read := child stdout upToEnd ] forkAt: Processor userInterruptPriority.
	backend lastChild writeStdout: 'first ' asByteArray.
	spawner poller tick.
	self assert: read isNil.
	backend lastChild writeStdout: 'second' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: read equals: 'first second' asByteArray
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputWrittenBeforeExitIsStillCollectedAfterIt [

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	spawner poller tick.
	self deny: child isRunning.
	backend lastChild writeStdout: 'late' asByteArray; endOutputs.
	spawner poller tick.
	self assert: child stdout upToEnd equals: 'late' asByteArray
]

{ #category : 'tests - output' }
SPChildProcessTest >> testAChattyChildCannotKeepThePollerBusyForever [

	| child |
	child := self spawn.
	1000 timesRepeat: [ backend lastChild writeStdout: #[ 1 ] ].
	spawner poller tick.
	self assert: child stdout nextAvailable size < 1000.
	[ spawner poller tick ] whileTrue.
	self assert: child stdout nextAvailable size > 0
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputThatIsNotPipedIsAlreadyAtEnd [

	| child |
	child := (((SPCommand program: 'tool') stdout: SPStreamWiring null) stderr: SPStreamWiring inherit) spawnIn: spawner.
	self assert: child stdout atEnd.
	self assert: child stderr upToEnd equals: #[  ]
]

{ #category : 'tests - output' }
SPChildProcessTest >> testMergedStderrIsAlreadyAtEnd [

	| child |
	child := (SPCommand program: 'tool') mergeStderr spawnIn: spawner.
	self assert: child stderr atEnd.
	self deny: child stdout atEnd
]

{ #category : 'tests - text' }
SPChildProcessTest >> testTextIsDecodedAsUtf8 [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'café' utf8Encoded; exitWith: 0.
	spawner poller tick.
	self assert: child stdout text upToEnd equals: 'café'
]

{ #category : 'tests - text' }
SPChildProcessTest >> testACharacterSplitAcrossReadsIsDecodedOnce [

	| child encoded text |
	child := self spawn.
	text := child stdout text.
	encoded := 'é' utf8Encoded.
	backend lastChild writeStdout: (encoded first: 1).
	spawner poller tick.
	self assert: text nextAvailable equals: ''.
	backend lastChild writeStdout: (encoded allButFirst: 1).
	spawner poller tick.
	self assert: text nextAvailable equals: 'é'
]

{ #category : 'tests - text' }
SPChildProcessTest >> testTextCanBeReadLineByLine [

	| child text |
	child := self spawn.
	text := child stdout text.
	backend lastChild writeStdout: ('one' , String lf , 'two' , String crlf , 'three') utf8Encoded; exitWith: 0.
	spawner poller tick.
	self assert: text nextLine equals: 'one'.
	self assert: text nextLine equals: 'two'.
	self assert: text nextLine equals: 'three'.
	self assert: text nextLine isNil
]

{ #category : 'tests - text' }
SPChildProcessTest >> testReadingALineWaitsUntilTheLineIsComplete [

	| child line |
	child := self spawn.
	[ line := child stdout text nextLine ] forkAt: Processor userInterruptPriority.
	backend lastChild writeStdout: 'par' utf8Encoded.
	spawner poller tick.
	self assert: line isNil.
	backend lastChild writeStdout: ('tial' , String lf) utf8Encoded.
	spawner poller tick.
	self assert: line equals: 'partial'
]

{ #category : 'running' }
SPChildProcessTest >> inBackground: aBlock [
	"Run aBlock in a Pharo Process of its own, which gets to run at once, as far as it can"

	^ aBlock forkAt: Processor userInterruptPriority
]

{ #category : 'tests - input' }
SPChildProcessTest >> testBytesWrittenToStdinReachTheChild [

	| child |
	child := self spawn.
	self inBackground: [ child stdin nextPutAll: #[ 1 2 3 ] ].
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 1 2 3 ]
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingWaitsUntilTheChildAcceptedEverything [

	| child written |
	child := self spawn.
	backend lastChild acceptAtMost: 2.
	written := false.
	self inBackground: [
		child stdin nextPutAll: #[ 1 2 3 4 5 ].
		written := true ].
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 1 2 ].
	self deny: written.
	spawner poller tick; tick.
	self assert: backend lastChild received equals: #[ 1 2 3 4 5 ].
	self assert: written
]

{ #category : 'tests - input' }
SPChildProcessTest >> testAChildThatDoesNotReadKeepsTheWriterWaiting [

	| child written |
	child := self spawn.
	backend lastChild acceptAtMost: 0.
	written := false.
	self inBackground: [
		child stdin nextPutAll: #[ 1 ].
		written := true ].
	self deny: spawner poller tick.
	self deny: written
]

{ #category : 'tests - input' }
SPChildProcessTest >> testTextIsWrittenAsUtf8 [

	| child |
	child := self spawn.
	self inBackground: [ child stdin nextPutAllText: 'café' ].
	spawner poller tick.
	self assert: backend lastChild received equals: 'café' utf8Encoded
]

{ #category : 'tests - input' }
SPChildProcessTest >> testClosingStdinEndsTheInputOfTheChild [

	| child |
	child := self spawn.
	child stdin close.
	self deny: backend lastChild hasStdinClosed.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPChildProcessTest >> testStdinIsClosedOnlyAfterEverythingWasAccepted [

	| child |
	child := self spawn.
	backend lastChild acceptAtMost: 1.
	self inBackground: [ child stdin nextPutAll: #[ 1 2 ] ].
	child stdin close.
	spawner poller tick.
	self deny: backend lastChild hasStdinClosed.
	spawner poller tick; tick.
	self assert: backend lastChild received equals: #[ 1 2 ].
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingToAChildThatStoppedReadingSignalsABrokenPipe [

	| child failure |
	child := self spawn.
	backend lastChild breakStdin.
	self inBackground: [
		[ child stdin nextPutAll: #[ 1 ] ]
			on: SPBrokenPipe
			do: [ :broken | failure := broken ] ].
	spawner poller tick.
	self assert: failure isNotNil
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingAfterCloseSignalsABrokenPipe [

	| child |
	child := self spawn.
	child stdin close.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPBrokenPipe
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingToStdinThatIsNotPipedSignalsABrokenPipe [

	| child |
	child := ((SPCommand program: 'tool') stdin: SPStreamWiring null) spawnIn: spawner.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPBrokenPipe
]

{ #category : 'tests - input' }
SPChildProcessTest >> testAChildWithUnsentInputIsStillServicedAfterItsOutputsEnded [

	| child |
	child := self spawn.
	backend lastChild acceptAtMost: 0; endOutputs.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPBrokenPipe do: [ :broken | ] ].
	spawner poller tick.
	backend lastChild acceptAtMost: 1.
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 1 ]
]

{ #category : 'tests - stopping' }
SPChildProcessTest >> testStopRequestsAreHandedToTheBackend [

	| child |
	child := self spawn.
	child terminate; kill; signal: 2.
	self assert: backend lastChild stopRequests equals: #( #terminate #kill 2 )
]

{ #category : 'tests - stopping' }
SPChildProcessTest >> testStoppingAnEndedChildDoesNothing [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	child terminate; kill.
	self assert: backend lastChild stopRequests isEmpty
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAFinishedChildIsReleasedByItselfAndKeepsWhatItObserved [

	| child |
	child := self spawn.
	backend lastChild writeStdout: #[ 7 ]; exitWith: 2.
	self deny: backend lastChild isReleased.
	spawner poller tick.
	self assert: backend lastChild isReleased.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 2).
	self assert: child waitForExit equals: (SPExitStatus exitCode: 2).
	self assert: child stdout upToEnd equals: #[ 7 ]
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAChildWhoseOutputHasNotEndedIsNotReleasedYet [

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	spawner poller tick.
	self deny: backend lastChild isReleased
]

{ #category : 'tests - release' }
SPChildProcessTest >> testReleasingARunningChildGivesItUpWithoutStoppingIt [

	| child |
	child := self spawn.
	child release.
	self assert: backend lastChild isReleased.
	self assert: backend lastChild stopRequests isEmpty.
	self assert: child stdout atEnd.
	self should: [ child waitForExit ] raise: SPInvalidHandle.
	self should: [ child terminate ] raise: SPInvalidHandle.
	backend lastChild writeStdout: #[ 1 ].
	self deny: spawner poller tick
]

{ #category : 'tests - release' }
SPChildProcessTest >> testReleasingResumesWhoeverWaitsForTheChild [

	| child outcome |
	child := self spawn.
	self inBackground: [
		outcome := [ child waitForExit ]
			           on: SPInvalidHandle
			           do: [ :invalid | #invalid ] ].
	child release.
	self assert: outcome equals: #invalid
]

{ #category : 'tests - release' }
SPChildProcessTest >> testReleasingTwiceIsHarmless [

	| child |
	child := self spawn.
	child release; release.
	self assert: backend lastChild isReleased
]

{ #category : 'tests - release' }
SPChildProcessTest >> testChildrenOfAnEarlierImageSessionAreAbandonedWithoutTouchingTheBackend [

	| child |
	child := self spawn.
	spawner abandonChildren.
	self deny: backend lastChild isReleased.
	self should: [ child waitForExit ] raise: SPInvalidHandle.
	self should: [ child kill ] raise: SPInvalidHandle.
	self deny: spawner poller tick
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testOutputCanBeDeliveredToACallbackInAPharoProcessOfItsOwn [

	| child delivered deliveringProcess done |
	child := self spawn.
	delivered := OrderedCollection new.
	done := Semaphore new.
	child onStdout: [ :bytes |
		deliveringProcess := Processor activeProcess.
		delivered add: bytes.
		done signal ].
	backend lastChild writeStdout: #[ 1 2 ].
	spawner poller tick.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: delivered asArray equals: { #[ 1 2 ] }.
	self deny: deliveringProcess identicalTo: Processor activeProcess
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testOutputCollectedBeforeTheCallbackWasSetIsDeliveredToo [

	| child delivered done |
	child := self spawn.
	backend lastChild writeStderr: #[ 9 ].
	spawner poller tick.
	done := Semaphore new.
	child onStderr: [ :bytes |
		delivered := bytes.
		done signal ].
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: delivered equals: #[ 9 ]
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testOutputGivenToACallbackCannotBeReadAsWell [

	| child |
	child := self spawn.
	child onStdout: [ :bytes | ].
	self should: [ child stdout nextAvailable ] raise: SPError.
	self should: [ child stdout upToEnd ] raise: SPError
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testExitCallbackComesAfterAllOutput [

	| child events done |
	child := self spawn.
	events := OrderedCollection new.
	done := Semaphore new.
	child onStdout: [ :bytes | events add: bytes ].
	child onExit: [ :status |
		events add: status.
		done signal ].
	backend lastChild writeStdout: #[ 1 ]; exitWith: 4.
	spawner poller tick.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: events asArray equals: {
			#[ 1 ].
			(SPExitStatus exitCode: 4) }
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testExitCallbackSetAfterTheEndIsStillCalled [

	| child observed done |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	done := Semaphore new.
	child onExit: [ :status |
		observed := status.
		done signal ].
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: observed equals: (SPExitStatus exitCode: 0)
]

{ #category : 'tests - result' }
SPChildProcessTest >> testResultHoldsExitStatusAndAllOutput [

	| child result |
	child := self spawn.
	backend lastChild writeStdout: 'out' asByteArray; writeStderr: 'err' asByteArray; exitWith: 1.
	spawner poller tick.
	result := child result.
	self assert: result exitStatus equals: (SPExitStatus exitCode: 1).
	self assert: result stdout equals: 'out' asByteArray.
	self assert: result stderr equals: 'err' asByteArray
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingToAFinishedChildSignalsABrokenPipe [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPBrokenPipe
]

{ #category : 'tests - input' }
SPChildProcessTest >> testClosingStdinIsRetriedUntilTheBackendHasDeliveredEverything [

	| child |
	child := self spawn.
	backend lastChild postponeClosingStdin: 2.
	child stdin close.
	spawner poller tick; tick.
	self deny: backend lastChild hasStdinClosed.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testAnOutputIsClosedOnceItHasEnded [

	| child |
	child := self spawn.
	spawner poller tick.
	self deny: backend lastChild hasStdoutClosed.
	backend lastChild endOutputs.
	spawner poller tick.
	self assert: backend lastChild hasStdoutClosed.
	self assert: backend lastChild hasStderrClosed.
	self assert: child isRunning
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testReleasingClosesTheStreamsThatAreStillOpen [

	| child |
	child := self spawn.
	child release.
	self assert: backend lastChild hasStdinClosed.
	self assert: backend lastChild hasStdoutClosed.
	self assert: backend lastChild hasStderrClosed.
	self deny: backend lastChild isForgotten
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testAbandoningClosesNothing [

	self spawn.
	spawner abandonChildren.
	self deny: backend lastChild hasStdinClosed.
	self deny: backend lastChild hasStdoutClosed.
	self deny: backend lastChild hasStderrClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testACompletedChildClosesAStdinLeftOpenAndIsForgotten [

	self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed.
	self assert: backend lastChild isForgotten
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testABrokenPipeClosesStdin [

	| child |
	child := self spawn.
	backend lastChild breakStdin.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPBrokenPipe do: [ :broken | ] ].
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testTheExitIsAskedOnlyOnce [
	"The fake backend signals an error when asked again, as the identifier may then belong to another process"

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	spawner poller tick; tick; tick.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 0)
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testStreamsThatAreNotPipedAreNeverUsed [
	"The fake backend hands out no identifier for them, so using one would fail"

	| child |
	child := ((((SPCommand program: 'tool') stdin: SPStreamWiring null) stdout: SPStreamWiring inherit) mergeStderr) spawnIn: spawner.
	child stdin close.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: child exitStatus isSuccess.
	self assert: backend lastChild isForgotten
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAPollerNeverServicesChildrenOfAnEarlierImageSession [
	"After the image was saved and restarted the Poller may tick before anybody told it: the identifiers it holds then belong to another operating-system process"

	| child polls |
	child := self spawn.
	spawner poller tick.
	polls := backend lastChild exitPollCount.
	spawner poller pretendTheImageWasRestarted.
	backend lastChild writeStdout: #[ 1 ].
	self deny: spawner poller tick.
	self assert: backend lastChild exitPollCount equals: polls.
	self deny: backend lastChild hasStdoutClosed.
	self deny: child isAttached.
	self should: [ child waitForExit ] raise: SPInvalidHandle
]

{ #category : 'tests - failures' }
SPChildProcessTest >> testAChildThatCannotBeServicedIsGivenUpAndTheOthersCarryOn [
	"An error while servicing one child must not stop the Poller for the others"

	| broken healthy |
	broken := self spawn.
	backend lastChild failReadingWith: 'Bad file descriptor'.
	healthy := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: healthy exitStatus isSuccess.
	self deny: broken isAttached.
	self
		should: [ broken waitForExit ]
		raise: SPInvalidHandle
		whoseDescriptionIncludes: 'Bad file descriptor'
		description: 'the reason is kept'.
	self assert: broken stdout atEnd
]

{ #category : 'tests - release' }
SPChildProcessTest >> testReleasingAChildWhoseExitWasSeenForgetsIt [
	"The Shim reports an exit once: such a process must not be handed back to be polled again"

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	spawner poller tick.
	child release.
	self assert: backend lastChild isForgotten.
	self assert: backend lastChild hasStdoutClosed.
	self deny: child isAttached.
	self assert: child waitForExit isSuccess
]
