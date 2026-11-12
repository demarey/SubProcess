Class {
	#name : 'SPChildProcessTest',
	#superclass : 'TestCase',
	#instVars : [
		'shim',
		'system'
	],
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'running' }
SPChildProcessTest >> setUp [

	super setUp.
	shim := SPFakeShim new.
	system := SPSystem shim: shim poller: SPSteppedPoller new
]

{ #category : 'running' }
SPChildProcessTest >> spawn [

	^ (SPCommand program: 'tool') spawnIn: system
]

{ #category : 'tests - spawning' }
SPChildProcessTest >> testFailedSpawnIsSignalled [

	shim failSpawningWith: 'No such file or directory'.
	self
		should: [ self spawn ]
		raise: SPSpawnFailed
		whoseDescriptionIncludes: 'No such file or directory'
		description: 'the reason given by the operating system is kept'
]

{ #category : 'tests - spawning' }
SPChildProcessTest >> testSpawnHandsTheCommandAndItsEnvironmentToTheShim [

	| command |
	system environmentVariables: { ('HOME' -> '/home/me') } asDictionary.
	command := (SPCommand program: 'tool') environmentAt: 'LANG' put: 'C'.
	command spawnIn: system.
	self assert: shim lastChild command identicalTo: command.
	self assert: shim lastChild environment asSet equals: #( 'HOME=/home/me' 'LANG=C' ) asSet
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testChildIsRunningUntilItsExitIsObserved [

	| child |
	child := self spawn.
	system poller tick.
	self assert: child isRunning.
	self assert: child exitStatus isNil.
	shim lastChild exitWith: 3.
	system poller tick.
	self deny: child isRunning.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 3)
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testWaitingForExitAnswersTheExitStatus [

	| child |
	child := self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
	self assert: child waitForExit equals: (SPExitStatus exitCode: 0)
]

{ #category : 'tests - exit' }
SPChildProcessTest >> testWaitingForExitResumesWhenTheChildEnds [

	| child waiter observed |
	child := self spawn.
	waiter := [ observed := child waitForExit ] forkAt: Processor userInterruptPriority.
	self assert: observed isNil.
	shim lastChild exitWith: 5.
	system poller tick.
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
SPChildProcessTest >> testChildHasThePidGivenByTheShim [

	self assert: self spawn pid equals: 4242
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputIsCollectedInTheBackground [

	| child |
	child := self spawn.
	shim lastChild writeStdout: 'ab' asByteArray; writeStdout: 'cd' asByteArray; writeStderr: 'oops' asByteArray.
	system poller tick.
	self assert: child stdout nextAvailable equals: 'abcd' asByteArray.
	self assert: child stderr nextAvailable equals: 'oops' asByteArray.
	self assert: child stdout nextAvailable equals: #[  ]
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputIsAtEndOnceItEndedAndWasRead [

	| child |
	child := self spawn.
	shim lastChild writeStdout: 'ab' asByteArray; exitWith: 0.
	self deny: child stdout atEnd.
	system poller tick.
	self deny: child stdout atEnd.
	child stdout nextAvailable.
	self assert: child stdout atEnd
]

{ #category : 'tests - output' }
SPChildProcessTest >> testReadingUpToEndWaitsForTheEndOfTheStream [

	| child read |
	child := self spawn.
	[ read := child stdout upToEnd ] forkAt: Processor userInterruptPriority.
	shim lastChild writeStdout: 'first ' asByteArray.
	system poller tick.
	self assert: read isNil.
	shim lastChild writeStdout: 'second' asByteArray; exitWith: 0.
	system poller tick.
	self assert: read equals: 'first second' asByteArray
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputWrittenBeforeExitIsStillCollectedAfterIt [

	| child |
	child := self spawn.
	shim lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	system poller tick.
	self deny: child isRunning.
	shim lastChild writeStdout: 'late' asByteArray; endOutputs.
	system poller tick.
	self assert: child stdout upToEnd equals: 'late' asByteArray
]

{ #category : 'tests - output' }
SPChildProcessTest >> testAChattyChildCannotKeepThePollerBusyForever [

	| child |
	child := self spawn.
	1000 timesRepeat: [ shim lastChild writeStdout: #[ 1 ] ].
	system poller tick.
	self assert: child stdout nextAvailable size < 1000.
	[ system poller tick ] whileTrue.
	self assert: child stdout nextAvailable size > 0
]

{ #category : 'tests - output' }
SPChildProcessTest >> testOutputThatIsNotPipedIsAlreadyAtEnd [

	| child |
	child := (((SPCommand program: 'tool') stdout: SPStreamWiring null) stderr: SPStreamWiring inherit) spawnIn: system.
	self assert: child stdout atEnd.
	self assert: child stderr upToEnd equals: #[  ]
]

{ #category : 'tests - output' }
SPChildProcessTest >> testMergedStderrIsAlreadyAtEnd [

	| child |
	child := (SPCommand program: 'tool') mergeStderr spawnIn: system.
	self assert: child stderr atEnd.
	self deny: child stdout atEnd
]

{ #category : 'tests - text' }
SPChildProcessTest >> testTextIsDecodedAsUtf8 [

	| child |
	child := self spawn.
	shim lastChild writeStdout: 'café' utf8Encoded; exitWith: 0.
	system poller tick.
	self assert: child stdout text upToEnd equals: 'café'
]

{ #category : 'tests - text' }
SPChildProcessTest >> testACharacterSplitAcrossReadsIsDecodedOnce [

	| child encoded text |
	child := self spawn.
	text := child stdout text.
	encoded := 'é' utf8Encoded.
	shim lastChild writeStdout: (encoded first: 1).
	system poller tick.
	self assert: text nextAvailable equals: ''.
	shim lastChild writeStdout: (encoded allButFirst: 1).
	system poller tick.
	self assert: text nextAvailable equals: 'é'
]

{ #category : 'tests - text' }
SPChildProcessTest >> testTextCanBeReadLineByLine [

	| child text |
	child := self spawn.
	text := child stdout text.
	shim lastChild writeStdout: ('one' , String lf , 'two' , String crlf , 'three') utf8Encoded; exitWith: 0.
	system poller tick.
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
	shim lastChild writeStdout: 'par' utf8Encoded.
	system poller tick.
	self assert: line isNil.
	shim lastChild writeStdout: ('tial' , String lf) utf8Encoded.
	system poller tick.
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
	system poller tick.
	self assert: shim lastChild received equals: #[ 1 2 3 ]
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingWaitsUntilTheChildAcceptedEverything [

	| child written |
	child := self spawn.
	shim lastChild acceptAtMost: 2.
	written := false.
	self inBackground: [
		child stdin nextPutAll: #[ 1 2 3 4 5 ].
		written := true ].
	system poller tick.
	self assert: shim lastChild received equals: #[ 1 2 ].
	self deny: written.
	system poller tick; tick.
	self assert: shim lastChild received equals: #[ 1 2 3 4 5 ].
	self assert: written
]

{ #category : 'tests - input' }
SPChildProcessTest >> testAChildThatDoesNotReadKeepsTheWriterWaiting [

	| child written |
	child := self spawn.
	shim lastChild acceptAtMost: 0.
	written := false.
	self inBackground: [
		child stdin nextPutAll: #[ 1 ].
		written := true ].
	self deny: system poller tick.
	self deny: written
]

{ #category : 'tests - input' }
SPChildProcessTest >> testTextIsWrittenAsUtf8 [

	| child |
	child := self spawn.
	self inBackground: [ child stdin nextPutAllText: 'café' ].
	system poller tick.
	self assert: shim lastChild received equals: 'café' utf8Encoded
]

{ #category : 'tests - input' }
SPChildProcessTest >> testClosingStdinEndsTheInputOfTheChild [

	| child |
	child := self spawn.
	child stdin close.
	self deny: shim lastChild hasStdinClosed.
	system poller tick.
	self assert: shim lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPChildProcessTest >> testStdinIsClosedOnlyAfterEverythingWasAccepted [

	| child |
	child := self spawn.
	shim lastChild acceptAtMost: 1.
	self inBackground: [ child stdin nextPutAll: #[ 1 2 ] ].
	child stdin close.
	system poller tick.
	self deny: shim lastChild hasStdinClosed.
	system poller tick; tick.
	self assert: shim lastChild received equals: #[ 1 2 ].
	self assert: shim lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingToAChildThatStoppedReadingSignalsABrokenPipe [

	| child failure |
	child := self spawn.
	shim lastChild breakStdin.
	self inBackground: [
		[ child stdin nextPutAll: #[ 1 ] ]
			on: SPBrokenPipe
			do: [ :broken | failure := broken ] ].
	system poller tick.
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
	child := ((SPCommand program: 'tool') stdin: SPStreamWiring null) spawnIn: system.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPBrokenPipe
]

{ #category : 'tests - input' }
SPChildProcessTest >> testAChildWithUnsentInputIsStillServicedAfterItsOutputsEnded [

	| child |
	child := self spawn.
	shim lastChild acceptAtMost: 0; endOutputs.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPBrokenPipe do: [ :broken | ] ].
	system poller tick.
	shim lastChild acceptAtMost: 1.
	system poller tick.
	self assert: shim lastChild received equals: #[ 1 ]
]

{ #category : 'tests - stopping' }
SPChildProcessTest >> testStopRequestsAreHandedToTheShim [

	| child |
	child := self spawn.
	child terminate; kill; signal: 2.
	self assert: shim lastChild stopRequests equals: #( #terminate #kill 2 )
]

{ #category : 'tests - stopping' }
SPChildProcessTest >> testStoppingAnEndedChildDoesNothing [

	| child |
	child := self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
	child terminate; kill.
	self assert: shim lastChild stopRequests isEmpty
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAFinishedChildIsReleasedByItselfAndKeepsWhatItObserved [

	| child |
	child := self spawn.
	shim lastChild writeStdout: #[ 7 ]; exitWith: 2.
	self deny: shim lastChild isReleased.
	system poller tick.
	self assert: shim lastChild isReleased.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 2).
	self assert: child waitForExit equals: (SPExitStatus exitCode: 2).
	self assert: child stdout upToEnd equals: #[ 7 ]
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAChildWhoseOutputHasNotEndedIsNotReleasedYet [

	| child |
	child := self spawn.
	shim lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	system poller tick.
	self deny: shim lastChild isReleased
]

{ #category : 'tests - release' }
SPChildProcessTest >> testReleasingARunningChildGivesItUpWithoutStoppingIt [

	| child |
	child := self spawn.
	child release.
	self assert: shim lastChild isReleased.
	self assert: shim lastChild stopRequests isEmpty.
	self assert: child stdout atEnd.
	self should: [ child waitForExit ] raise: SPInvalidHandle.
	self should: [ child terminate ] raise: SPInvalidHandle.
	shim lastChild writeStdout: #[ 1 ].
	self deny: system poller tick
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
	self assert: shim lastChild isReleased
]

{ #category : 'tests - release' }
SPChildProcessTest >> testChildrenOfAnEarlierImageSessionAreAbandonedWithoutTouchingTheShim [

	| child |
	child := self spawn.
	system abandonChildren.
	self deny: shim lastChild isReleased.
	self should: [ child waitForExit ] raise: SPInvalidHandle.
	self should: [ child kill ] raise: SPInvalidHandle.
	self deny: system poller tick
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
	shim lastChild writeStdout: #[ 1 2 ].
	system poller tick.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: delivered asArray equals: { #[ 1 2 ] }.
	self deny: deliveringProcess identicalTo: Processor activeProcess
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testOutputCollectedBeforeTheCallbackWasSetIsDeliveredToo [

	| child delivered done |
	child := self spawn.
	shim lastChild writeStderr: #[ 9 ].
	system poller tick.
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
	shim lastChild writeStdout: #[ 1 ]; exitWith: 4.
	system poller tick.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: events asArray equals: {
			#[ 1 ].
			(SPExitStatus exitCode: 4) }
]

{ #category : 'tests - callbacks' }
SPChildProcessTest >> testExitCallbackSetAfterTheEndIsStillCalled [

	| child observed done |
	child := self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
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
	shim lastChild writeStdout: 'out' asByteArray; writeStderr: 'err' asByteArray; exitWith: 1.
	system poller tick.
	result := child result.
	self assert: result exitStatus equals: (SPExitStatus exitCode: 1).
	self assert: result stdout equals: 'out' asByteArray.
	self assert: result stderr equals: 'err' asByteArray
]

{ #category : 'tests - input' }
SPChildProcessTest >> testWritingToAFinishedChildSignalsABrokenPipe [

	| child |
	child := self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPBrokenPipe
]

{ #category : 'tests - input' }
SPChildProcessTest >> testClosingStdinIsRetriedUntilTheShimHasDeliveredEverything [

	| child |
	child := self spawn.
	shim lastChild postponeClosingStdin: 2.
	child stdin close.
	system poller tick; tick.
	self deny: shim lastChild hasStdinClosed.
	system poller tick.
	self assert: shim lastChild hasStdinClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testAnOutputIsClosedOnceItHasEnded [

	| child |
	child := self spawn.
	system poller tick.
	self deny: shim lastChild hasStdoutClosed.
	shim lastChild endOutputs.
	system poller tick.
	self assert: shim lastChild hasStdoutClosed.
	self assert: shim lastChild hasStderrClosed.
	self assert: child isRunning
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testReleasingClosesTheStreamsThatAreStillOpen [

	| child |
	child := self spawn.
	child release.
	self assert: shim lastChild hasStdinClosed.
	self assert: shim lastChild hasStdoutClosed.
	self assert: shim lastChild hasStderrClosed.
	self deny: shim lastChild isForgotten
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testAbandoningClosesNothing [

	self spawn.
	system abandonChildren.
	self deny: shim lastChild hasStdinClosed.
	self deny: shim lastChild hasStdoutClosed.
	self deny: shim lastChild hasStderrClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testACompletedChildClosesAStdinLeftOpenAndIsForgotten [

	self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
	self assert: shim lastChild hasStdinClosed.
	self assert: shim lastChild isForgotten
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testABrokenPipeClosesStdin [

	| child |
	child := self spawn.
	shim lastChild breakStdin.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPBrokenPipe do: [ :broken | ] ].
	system poller tick.
	self assert: shim lastChild hasStdinClosed
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testTheExitIsAskedOnlyOnce [
	"The fake shim signals an error when asked again, as the identifier may then belong to another process"

	| child |
	child := self spawn.
	shim lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	system poller tick; tick; tick.
	self assert: child exitStatus equals: (SPExitStatus exitCode: 0)
]

{ #category : 'tests - identifiers' }
SPChildProcessTest >> testStreamsThatAreNotPipedAreNeverUsed [
	"The fake shim hands out no identifier for them, so using one would fail"

	| child |
	child := ((((SPCommand program: 'tool') stdin: SPStreamWiring null) stdout: SPStreamWiring inherit) mergeStderr) spawnIn: system.
	child stdin close.
	shim lastChild exitWith: 0.
	system poller tick.
	self assert: child exitStatus isSuccess.
	self assert: shim lastChild isForgotten
]

{ #category : 'tests - release' }
SPChildProcessTest >> testAPollerNeverServicesChildrenOfAnEarlierImageSession [
	"After the image was saved and restarted the Poller may tick before anybody told it: the identifiers it holds then belong to another operating-system process"

	| child polls |
	child := self spawn.
	system poller tick.
	polls := shim lastChild exitPollCount.
	system poller pretendTheImageWasRestarted.
	shim lastChild writeStdout: #[ 1 ].
	self deny: system poller tick.
	self assert: shim lastChild exitPollCount equals: polls.
	self deny: shim lastChild hasStdoutClosed.
	self deny: child isAttached.
	self should: [ child waitForExit ] raise: SPInvalidHandle
]

{ #category : 'tests - failures' }
SPChildProcessTest >> testAChildThatCannotBeServicedIsGivenUpAndTheOthersCarryOn [
	"An error while servicing one child must not stop the Poller for the others"

	| broken healthy |
	broken := self spawn.
	shim lastChild failReadingWith: 'Bad file descriptor'.
	healthy := self spawn.
	shim lastChild exitWith: 0.
	system poller tick.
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
	shim lastChild endWithoutEndingOutputs: (SPExitStatus exitCode: 0).
	system poller tick.
	child release.
	self assert: shim lastChild isForgotten.
	self assert: shim lastChild hasStdoutClosed.
	self deny: child isAttached.
	self assert: child waitForExit isSuccess
]
