Class {
	#name : 'SPXChildProcessTest',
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
SPXChildProcessTest >> setUp [

	super setUp.
	backend := SPXFakeBackend new.
	spawner := SPXSpawner backend: backend poller: SPXSteppedPoller new
]

{ #category : 'running' }
SPXChildProcessTest >> spawn [

	^ (SPXCommand program: 'tool') spawnIn: spawner
]

{ #category : 'tests - spawning' }
SPXChildProcessTest >> testFailedSpawnIsSignalled [

	backend failSpawningWith: 'No such file or directory'.
	self
		should: [ self spawn ]
		raise: SPXSpawnFailed
		whoseDescriptionIncludes: 'No such file or directory'
		description: 'the reason given by the operating system is kept'
]

{ #category : 'tests - spawning' }
SPXChildProcessTest >> testSpawnHandsTheCommandAndItsEnvironmentToTheBackend [

	| command |
	spawner environmentVariables: { ('HOME' -> '/home/me') } asDictionary.
	command := (SPXCommand program: 'tool') environmentAt: 'LANG' put: 'C'.
	command spawnIn: spawner.
	self assert: backend lastChild command identicalTo: command.
	self assert: backend lastChild environment asSet equals: #( 'HOME=/home/me' 'LANG=C' ) asSet
]

{ #category : 'tests - exit' }
SPXChildProcessTest >> testChildIsRunningUntilItsExitIsObserved [

	| child |
	child := self spawn.
	spawner poller tick.
	self assert: child isRunning.
	self assert: child exitStatus isNil.
	backend lastChild exitWith: 3.
	spawner poller tick.
	self deny: child isRunning.
	self assert: child exitStatus equals: (SPXExitStatus exitCode: 3)
]

{ #category : 'tests - exit' }
SPXChildProcessTest >> testWaitingForExitAnswersTheExitStatus [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: child waitForExit equals: (SPXExitStatus exitCode: 0)
]

{ #category : 'tests - exit' }
SPXChildProcessTest >> testWaitingForExitResumesWhenTheChildEnds [

	| child waiter observed |
	child := self spawn.
	waiter := [ observed := child waitForExit ] forkAt: Processor userInterruptPriority.
	self assert: observed isNil.
	backend lastChild exitWith: 5.
	spawner poller tick.
	self assert: observed equals: (SPXExitStatus exitCode: 5).
	self assert: waiter isTerminated
]

{ #category : 'tests - exit' }
SPXChildProcessTest >> testWaitingWithADeadlineAnswersNilWhileTheChildRuns [

	| child |
	child := self spawn.
	self assert: (child waitForExitFor: 5 milliSeconds) isNil.
	self assert: child isRunning
]

{ #category : 'tests - exit' }
SPXChildProcessTest >> testChildHasThePidGivenByTheBackend [

	self assert: self spawn pid equals: 4242
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testOutputIsCollectedInTheBackground [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'ab' asByteArray; writeStdout: 'cd' asByteArray; writeStderr: 'oops' asByteArray.
	spawner poller tick.
	self assert: child stdout nextAvailable equals: 'abcd' asByteArray.
	self assert: child stderr nextAvailable equals: 'oops' asByteArray.
	self assert: child stdout nextAvailable equals: #[  ]
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testOutputIsAtEndOnceItEndedAndWasRead [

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
SPXChildProcessTest >> testReadingUpToEndWaitsForTheEndOfTheStream [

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
SPXChildProcessTest >> testOutputWrittenBeforeExitIsStillCollectedAfterIt [

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick.
	self deny: child isRunning.
	backend lastChild writeStdout: 'late' asByteArray; endOutputs.
	spawner poller tick.
	self assert: child stdout upToEnd equals: 'late' asByteArray
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testAChattyChildCannotKeepThePollerBusyForever [

	| child |
	child := self spawn.
	1000 timesRepeat: [ backend lastChild writeStdout: #[ 1 ] ].
	spawner poller tick.
	self assert: child stdout nextAvailable size < 1000.
	[ spawner poller tick ] whileTrue.
	self assert: child stdout nextAvailable size > 0
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testOutputThatIsNotPipedIsAlreadyAtEnd [

	| child |
	child := (((SPXCommand program: 'tool') stdout: SPXStreamWiring null) stderr: SPXStreamWiring inherit) spawnIn: spawner.
	self assert: child stdout atEnd.
	self assert: child stderr upToEnd equals: #[  ]
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testMergedStderrIsAlreadyAtEnd [

	| child |
	child := (SPXCommand program: 'tool') mergeStderr spawnIn: spawner.
	self assert: child stderr atEnd.
	self deny: child stdout atEnd
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testTextIsDecodedAsUtf8 [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'café' utf8Encoded; exitWith: 0.
	spawner poller tick.
	self assert: child stdout text upToEnd equals: 'café'
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testACharacterSplitAcrossReadsIsDecodedOnce [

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
SPXChildProcessTest >> testTextCanBeReadLineByLine [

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
SPXChildProcessTest >> testReadingALineWaitsUntilTheLineIsComplete [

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
SPXChildProcessTest >> inBackground: aBlock [
	"Run aBlock in a Pharo Process of its own, which gets to run at once, as far as it can"

	^ aBlock forkAt: Processor userInterruptPriority
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testBytesWrittenToStdinReachTheChild [

	| child |
	child := self spawn.
	self inBackground: [ child stdin nextPutAll: #[ 1 2 3 ] ].
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 1 2 3 ]
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testWritingWaitsUntilTheChildAcceptedEverything [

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
SPXChildProcessTest >> testAChildThatDoesNotReadKeepsTheWriterWaiting [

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
SPXChildProcessTest >> testTextIsWrittenAsUtf8 [

	| child |
	child := self spawn.
	self inBackground: [ child stdin nextPutAllText: 'café' ].
	spawner poller tick.
	self assert: backend lastChild received equals: 'café' utf8Encoded
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testClosingStdinEndsTheInputOfTheChild [

	| child |
	child := self spawn.
	child stdin close.
	self deny: backend lastChild hasStdinClosed.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testStdinIsClosedOnlyAfterEverythingWasAccepted [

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
SPXChildProcessTest >> testWritingToAChildThatStoppedReadingSignalsABrokenPipe [

	| child failure |
	child := self spawn.
	backend lastChild breakStdin.
	self inBackground: [
		[ child stdin nextPutAll: #[ 1 ] ]
			on: SPXBrokenPipe
			do: [ :broken | failure := broken ] ].
	spawner poller tick.
	self assert: failure isNotNil
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testWritingAfterCloseSignalsABrokenPipe [

	| child |
	child := self spawn.
	child stdin close.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPXBrokenPipe
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testWritingToStdinThatIsNotPipedSignalsABrokenPipe [

	| child |
	child := ((SPXCommand program: 'tool') stdin: SPXStreamWiring null) spawnIn: spawner.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPXBrokenPipe
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testAChildWithUnsentInputIsStillServicedAfterItsOutputsEnded [

	| child |
	child := self spawn.
	backend lastChild acceptAtMost: 0; endOutputs.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPXBrokenPipe do: [ :broken | ] ].
	spawner poller tick.
	backend lastChild acceptAtMost: 1.
	spawner poller tick.
	self assert: backend lastChild received equals: #[ 1 ]
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testStopRequestsAreHandedToTheBackend [

	| child |
	child := self spawn.
	child terminate; kill; signal: 2.
	self assert: backend lastChild stopRequests equals: #( #terminate #kill 2 )
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testStoppingAnEndedChildDoesNothing [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	child terminate; kill.
	self assert: backend lastChild stopRequests isEmpty
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testAFinishedChildIsReleasedByItselfAndKeepsWhatItObserved [

	| child |
	child := self spawn.
	backend lastChild writeStdout: #[ 7 ]; exitWith: 2.
	self deny: backend lastChild isReleased.
	spawner poller tick.
	self assert: backend lastChild isReleased.
	self assert: child exitStatus equals: (SPXExitStatus exitCode: 2).
	self assert: child waitForExit equals: (SPXExitStatus exitCode: 2).
	self assert: child stdout upToEnd equals: #[ 7 ]
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testAChildWhoseOutputHasNotEndedIsNotReleasedYet [

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick.
	self deny: backend lastChild isReleased
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testReleasingARunningChildGivesItUpWithoutStoppingIt [

	| child |
	child := self spawn.
	child release.
	self assert: backend lastChild isReleased.
	self assert: backend lastChild stopRequests isEmpty.
	self assert: child stdout atEnd.
	self should: [ child waitForExit ] raise: SPXInvalidHandle.
	self should: [ child terminate ] raise: SPXInvalidHandle.
	backend lastChild writeStdout: #[ 1 ].
	self deny: spawner poller tick
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testReleasingResumesWhoeverWaitsForTheChild [

	| child outcome |
	child := self spawn.
	self inBackground: [
		outcome := [ child waitForExit ]
			           on: SPXInvalidHandle
			           do: [ :invalid | #invalid ] ].
	child release.
	self assert: outcome equals: #invalid
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testReleasingTwiceIsHarmless [

	| child |
	child := self spawn.
	child release; release.
	self assert: backend lastChild isReleased
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testChildrenOfAnEarlierImageSessionAreAbandonedWithoutTouchingTheBackend [

	| child |
	child := self spawn.
	spawner abandonChildren.
	self deny: backend lastChild isReleased.
	self should: [ child waitForExit ] raise: SPXInvalidHandle.
	self should: [ child kill ] raise: SPXInvalidHandle.
	self deny: spawner poller tick
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testOutputCanBeDeliveredToACallbackInAPharoProcessOfItsOwn [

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
SPXChildProcessTest >> testOutputCollectedBeforeTheCallbackWasSetIsDeliveredToo [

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
SPXChildProcessTest >> testOutputGivenToACallbackCannotBeReadAsWell [

	| child |
	child := self spawn.
	child onStdout: [ :bytes | ].
	self should: [ child stdout nextAvailable ] raise: SPXError.
	self should: [ child stdout upToEnd ] raise: SPXError
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testExitCallbackComesAfterAllOutput [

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
			(SPXExitStatus exitCode: 4) }
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testExitCallbackSetAfterTheEndIsStillCalled [

	| child observed done |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	done := Semaphore new.
	child onExit: [ :status |
		observed := status.
		done signal ].
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: observed equals: (SPXExitStatus exitCode: 0)
]

{ #category : 'tests - result' }
SPXChildProcessTest >> testResultHoldsExitStatusAndAllOutput [

	| child result |
	child := self spawn.
	backend lastChild writeStdout: 'out' asByteArray; writeStderr: 'err' asByteArray; exitWith: 1.
	spawner poller tick.
	result := child result.
	self assert: result exitStatus equals: (SPXExitStatus exitCode: 1).
	self assert: result stdout equals: 'out' asByteArray.
	self assert: result stderr equals: 'err' asByteArray
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testWritingToAFinishedChildSignalsABrokenPipe [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self should: [ child stdin nextPutAll: #[ 1 ] ] raise: SPXBrokenPipe
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testClosingStdinIsRetriedUntilTheBackendHasDeliveredEverything [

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
SPXChildProcessTest >> testAnOutputIsClosedOnceItHasEnded [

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
SPXChildProcessTest >> testReleasingClosesTheStreamsThatAreStillOpen [

	| child |
	child := self spawn.
	child release.
	self assert: backend lastChild hasStdinClosed.
	self assert: backend lastChild hasStdoutClosed.
	self assert: backend lastChild hasStderrClosed.
	self deny: backend lastChild isForgotten
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testAChildSpawnedWhileChildrenAreAbandonedIsStillServiced [
	"Another Pharo Process may spawn while the children of an earlier session are abandoned: its child must not be dropped"

	| later |
	self spawn.
	spawner poller afterTheNextCriticalSectionDo: [ later := self spawn ].
	spawner abandonChildren.
	backend lastChild exitWith: 3.
	spawner poller tick.
	self assert: later exitStatus equals: (SPXExitStatus exitCode: 3)
]

{ #category : 'tests - identifiers' }
SPXChildProcessTest >> testAbandoningClosesNothing [

	self spawn.
	spawner abandonChildren.
	self deny: backend lastChild hasStdinClosed.
	self deny: backend lastChild hasStdoutClosed.
	self deny: backend lastChild hasStderrClosed
]

{ #category : 'tests - identifiers' }
SPXChildProcessTest >> testACompletedChildClosesAStdinLeftOpenAndIsForgotten [

	self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed.
	self assert: backend lastChild isForgotten
]

{ #category : 'tests - identifiers' }
SPXChildProcessTest >> testABrokenPipeClosesStdin [

	| child |
	child := self spawn.
	backend lastChild breakStdin.
	self inBackground: [ [ child stdin nextPutAll: #[ 1 ] ] on: SPXBrokenPipe do: [ :broken | ] ].
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed
]

{ #category : 'tests - identifiers' }
SPXChildProcessTest >> testTheExitIsAskedOnlyOnce [
	"The fake backend signals an error when asked again, as the identifier may then belong to another process"

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick; tick; tick.
	self assert: child exitStatus equals: (SPXExitStatus exitCode: 0)
]

{ #category : 'tests - identifiers' }
SPXChildProcessTest >> testStreamsThatAreNotPipedAreNeverUsed [
	"The fake backend hands out no identifier for them, so using one would fail"

	| child |
	child := ((((SPXCommand program: 'tool') stdin: SPXStreamWiring null) stdout: SPXStreamWiring inherit) mergeStderr) spawnIn: spawner.
	child stdin close.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assert: child exitStatus isSuccess.
	self assert: backend lastChild isForgotten
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testAPollerNeverServicesChildrenOfAnEarlierImageSession [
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
	self should: [ child waitForExit ] raise: SPXInvalidHandle
]

{ #category : 'tests - failures' }
SPXChildProcessTest >> testAChildThatCannotBeServicedIsGivenUpAndTheOthersCarryOn [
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
		raise: SPXInvalidHandle
		whoseDescriptionIncludes: 'Bad file descriptor'
		description: 'the reason is kept'.
	self assert: broken stdout atEnd
]

{ #category : 'tests - failures' }
SPXChildProcessTest >> testAChildGivenUpAfterAnErrorClosesItsStreamsAndReleasesItsProcess [
	"Otherwise its pipes stay open in the image and, on macOS and Linux, it stays a zombie once it ends"

	self spawn.
	backend lastChild failReadingWith: 'Bad file descriptor'.
	spawner poller tick.
	self assert: backend lastChild hasStdinClosed.
	self assert: backend lastChild hasStdoutClosed.
	self assert: backend lastChild hasStderrClosed.
	self assert: backend lastChild isReleased
]

{ #category : 'tests - failures' }
SPXChildProcessTest >> testAChildGivenUpAfterItsExitWasSeenIsForgotten [
	"The Shim reports an exit once: the process must not be handed back to be polled again"

	self spawn.
	backend lastChild endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	backend lastChild failReadingWith: 'Bad file descriptor'.
	spawner poller tick.
	self assert: backend lastChild isForgotten
]

{ #category : 'tests - failures' }
SPXChildProcessTest >> testAChildGivenUpAfterAnErrorIsReleasedEvenWhenItsStreamsCannotBeClosed [

	| child |
	child := self spawn.
	backend lastChild failReadingWith: 'Bad file descriptor'.
	backend lastChild failClosingWith: 'Input/output error'.
	spawner poller tick.
	self assert: backend lastChild isReleased.
	self deny: child isAttached.
	self assert: child stdout atEnd.
	self
		should: [ child waitForExit ]
		raise: SPXInvalidHandle
		whoseDescriptionIncludes: 'Bad file descriptor'
		description: 'the first error is the one kept'
]

{ #category : 'tests - release' }
SPXChildProcessTest >> testReleasingAChildWhoseExitWasSeenForgetsIt [
	"The Shim reports an exit once: such a process must not be handed back to be polled again"

	| child |
	child := self spawn.
	backend lastChild endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick.
	child release.
	self assert: backend lastChild isForgotten.
	self assert: backend lastChild hasStdoutClosed.
	self deny: child isAttached.
	self assert: child waitForExit isSuccess
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testAChildThatEndsByItselfWasNotStopped [

	| child |
	child := self spawn.
	backend lastChild exitWith: 1.
	spawner poller tick.
	self deny: child wasStopped
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testAChildAskedToStopWasStopped [

	#( #terminate #kill ) do: [ :request |
		| child |
		child := self spawn.
		self deny: child wasStopped.
		child perform: request.
		self assert: child wasStopped.
		backend lastChild exitWith: 1.
		spawner poller tick.
		self assert: child wasStopped ]
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testAChildSentASignalWasStopped [

	| child |
	child := self spawn.
	child signal: 15.
	self assert: child wasStopped
]

{ #category : 'tests - stopping' }
SPXChildProcessTest >> testStoppingAChildThatHasEndedDoesNotMarkItAsStopped [

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	child kill.
	self deny: child wasStopped
]

{ #category : 'tests - result' }
SPXChildProcessTest >> testWaitingForTheResultWithADeadlineAnswersNilWhileAnOutputIsOpen [

	| child |
	child := self spawn.
	self assert: (child resultWithin: 5 milliSeconds) isNil.
	backend lastChild writeStdout: 'out' asByteArray; endWithoutEndingOutputs: (SPXExitStatus exitCode: 0).
	spawner poller tick.
	self assert: (child resultWithin: 5 milliSeconds) isNil.
	backend lastChild endOutputs.
	spawner poller tick.
	self assert: (child resultWithin: 5 milliSeconds) stdoutString equals: 'out'
]

{ #category : 'tests - result' }
SPXChildProcessTest >> testWaitingForTheResultOfAReleasedChildIsRefused [

	| child |
	child := self spawn.
	child release.
	self should: [ child resultWithin: 5 milliSeconds ] raise: SPXInvalidHandle
]

{ #category : 'tests - result' }
SPXChildProcessTest >> testTheResultCanBeAskedAgain [

	| child |
	child := self spawn.
	backend lastChild writeStdout: 'out' asByteArray; writeStderr: 'err' asByteArray; exitWith: 0.
	spawner poller tick.
	child result.
	self assert: child result stdoutString equals: 'out'.
	self assert: child result stderrString equals: 'err'.
	self assert: (child resultWithin: 5 milliSeconds) stdoutString equals: 'out'
]

{ #category : 'tests - result' }
SPXChildProcessTest >> testEveryoneWaitingForTheResultGetsAllTheOutput [

	| child results |
	child := self spawn.
	results := OrderedCollection new.
	2 timesRepeat: [ self inBackground: [ results add: child result ] ].
	backend lastChild writeStdout: 'out' asByteArray; exitWith: 0.
	spawner poller tick.
	self assert: (results collect: [ :each | each stdoutString ]) asArray equals: #( 'out' 'out' )
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testReadingALineLeavesTheFollowingOnesToTheResult [

	| child |
	child := self spawn.
	backend lastChild writeStdout: ('one' , String lf , 'two' , String lf , 'three') utf8Encoded; exitWith: 0.
	spawner poller tick.
	self assert: child stdout text nextLine equals: 'one'.
	self assert: child result stdoutString equals: 'two' , String lf , 'three'
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testAnOutputIsNotAtEndWhileLinesAreLeft [

	| child |
	child := self spawn.
	backend lastChild writeStdout: ('one' , String lf , 'two') utf8Encoded; exitWith: 0.
	spawner poller tick.
	child stdout text nextLine.
	self deny: child stdout atEnd.
	child stdout text nextLine.
	self assert: child stdout atEnd
]

{ #category : 'tests - output' }
SPXChildProcessTest >> testBytesCanBeReadLineByLineWithTheirLineEnds [
	"In an encoding of one's own choice, here cp850"

	| child |
	child := self spawn.
	backend lastChild writeStdout: #[ 130 116 130 13 10 102 105 110 ]; exitWith: 0.
	spawner poller tick.
	self assert: (child stdout upToLineEnd decodeWith: 'cp850') equals: 'été' , String crlf.
	self assert: child stdout upToLineEnd equals: 'fin' asByteArray.
	self assert: child stdout upToLineEnd isEmpty
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> eventsOf: aChildProcess after: aBlock [
	"What the line callbacks of aChildProcess and its exit callback were given, in order, once aBlock was evaluated and the child has ended"

	| events done |
	events := OrderedCollection new.
	done := Semaphore new.
	aChildProcess onStdoutLine: [ :line | events add: 'out ' , line ].
	aChildProcess onStderrLine: [ :line | events add: 'err ' , line ].
	aChildProcess onExit: [ :status |
		events add: status.
		done signal ].
	aBlock value.
	self deny: (done waitTimeoutMilliseconds: 2000).
	^ events asArray
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testLinesAreDeliveredWholeAndDecodedHoweverTheyArrive [
	"The first chunk ends inside of a character, the second inside of a line end"

	| child bytes events |
	child := self spawn.
	bytes := ('café' , String crlf , String lf , 'thé' , String lf) utf8Encoded.
	events := self eventsOf: child after: [
		          backend lastChild writeStdout: (bytes first: 4).
		          spawner poller tick.
		          backend lastChild writeStdout: (bytes copyFrom: 5 to: 6).
		          spawner poller tick.
		          backend lastChild writeStdout: (bytes allButFirst: 6); exitWith: 0.
		          spawner poller tick ].
	self assert: events equals: {
			'out café'.
			'out '.
			'out thé'.
			(SPXExitStatus exitCode: 0) }
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testALastLineWithoutALineEndIsDeliveredBeforeTheExit [

	| child events |
	child := self spawn.
	events := self eventsOf: child after: [
		          backend lastChild writeStderr: 'unfinished' asByteArray; exitWith: 1.
		          spawner poller tick ].
	self assert: events equals: {
			'err unfinished'.
			(SPXExitStatus exitCode: 1) }
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testLinesCollectedBeforeTheCallbackWasSetAreDeliveredToo [

	| child events |
	child := self spawn.
	backend lastChild writeStdout: ('one' , String lf , 'two') asByteArray; exitWith: 0.
	spawner poller tick.
	events := self eventsOf: child after: [  ].
	self assert: events equals: {
			'out one'.
			'out two'.
			(SPXExitStatus exitCode: 0) }
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testALineIsDeliveredWhileTheChildIsStillRunning [

	| child delivered done |
	child := self spawn.
	delivered := OrderedCollection new.
	done := Semaphore new.
	child onStdoutLine: [ :line |
		delivered add: line.
		done signal ].
	backend lastChild writeStdout: ('one' , String lf , 'tw') asByteArray.
	spawner poller tick.
	self deny: (done waitTimeoutMilliseconds: 2000).
	self assert: (done waitTimeoutMilliseconds: 50).
	self assert: delivered asArray equals: #( 'one' )
]

{ #category : 'tests - callbacks' }
SPXChildProcessTest >> testLinesGivenToACallbackCannotBeReadAsWell [

	| child |
	child := self spawn.
	child onStdoutLine: [ :line | ].
	self should: [ child stdout text nextLine ] raise: SPXError.
	self should: [ child stdout upToEnd ] raise: SPXError
]

{ #category : 'tests - input' }
SPXChildProcessTest >> testSendingAllTheInputToAChildThatHasAlreadyEndedIsNoError [
	"It may end before the image gets to send it"

	| child |
	child := self spawn.
	backend lastChild exitWith: 0.
	spawner poller tick.
	child stdin sendAllAndClose: 'too late' asByteArray.
	self assert: backend lastChild received isEmpty.
	self assert: child result isSuccess
]

{ #category : 'tests' }
SPXChildProcessTest >> testANumberIsRefusedAsTheTimeToWait [
	"Whether the child has ended or not: a mistake must not depend on timing"

	| child |
	child := (SPXCommand program: 'tool') spawnIn: spawner.
	self assertNumbersAreRefusedAsTheTimeToWaitFor: child.
	backend lastChild exitWith: 0.
	spawner poller tick.
	self assertNumbersAreRefusedAsTheTimeToWaitFor: child
]

{ #category : 'private' }
SPXChildProcessTest >> assertNumbersAreRefusedAsTheTimeToWaitFor: child [

	{ [ child waitForExitFor: 5 ]. [ child resultWithin: 5 ] } do: [ :wait |
		self should: wait raise: SPXError whoseDescriptionIncludes: '5 seconds' description: 'the error shows a duration' ]
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testLinesArriveWhileTheChildRuns [

	| child lines ended |
	child := self spawn.
	lines := OrderedCollection new.
	ended := false.
	self inBackground: [
		child stdout text linesDo: [ :line | lines add: line ].
		ended := true ].
	backend lastChild writeStdout: ('one' , String lf , String crlf , 'tw') utf8Encoded.
	spawner poller tick.
	self assert: lines asArray equals: #( 'one' '' ).
	self deny: ended.
	backend lastChild writeStdout: 'o' utf8Encoded; exitWith: 0.
	spawner poller tick.
	self assert: lines asArray equals: #( 'one' '' 'two' ).
	self assert: ended
]

{ #category : 'tests - text' }
SPXChildProcessTest >> testTheResultCanBeAskedForAfterTheLines [

	| child |
	child := self spawn.
	backend lastChild
		writeStdout: ('one' , String lf) utf8Encoded;
		writeStderr: 'bad' utf8Encoded;
		exitWith: 2.
	spawner poller tick.
	child stdout text linesDo: [ :line |  ].
	self assert: child result exitCode equals: 2.
	self assert: child result stderrString equals: 'bad'
]
