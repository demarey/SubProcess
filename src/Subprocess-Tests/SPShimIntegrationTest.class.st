"
I test Subprocess end to end: real Child Processes spawned through the real Shim. The children are the test helper program built with the Shim; I am skipped unless the environment variable SP_TEST_HELPER holds its path.
"
Class {
	#name : 'SPShimIntegrationTest',
	#superclass : 'TestCase',
	#instVars : [
		'spawner'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'accessing' }
SPShimIntegrationTest class >> defaultTimeLimit [

	^ 30 seconds
]

{ #category : 'running' }
SPShimIntegrationTest >> helper: arguments [
	"A Command running the test helper program"

	^ (SPCommand program: self helperPath) arguments: arguments
]

{ #category : 'running' }
SPShimIntegrationTest >> helperPath [

	^ OSEnvironment current at: 'SP_TEST_HELPER' ifAbsent: [ self skip: 'SP_TEST_HELPER is not set' ]
]

{ #category : 'running' }
SPShimIntegrationTest >> setUp [

	super setUp.
	self helperPath.
	spawner := SPSpawner backend: SubProcessLibrary uniqueInstance poller: SPPoller new
]

{ #category : 'running' }
SPShimIntegrationTest >> tearDown [

	spawner ifNotNil: [ spawner releaseChildren ].
	super tearDown
]

{ #category : 'tests' }
SPShimIntegrationTest >> testArgumentsReachTheChildUnchanged [

	| result |
	result := (self helper: #( 'args' 'two words' '' 'été "quoted"' )) runIn: spawner.
	self assert: result stdoutString equals: '[two words][][été "quoted"]'
]

{ #category : 'tests' }
SPShimIntegrationTest >> testCallbacksReceiveTheOutputAndTheExit [

	| child received exited |
	received := WriteStream on: ByteArray new.
	exited := Semaphore new.
	child := (self helper: #( 'out' '100000' )) spawnIn: spawner.
	child onStdout: [ :bytes | received nextPutAll: bytes ].
	child onExit: [ :status | exited signal ].
	self deny: (exited waitTimeoutSeconds: 10).
	self assert: received contents size equals: 100000
]

{ #category : 'tests' }
SPShimIntegrationTest >> testChildRunsInTheGivenWorkingDirectory [

	| directory result |
	directory := FileLocator temp asFileReference resolve canonicalize.
	result := ((self helper: #( 'cwd' )) workingDirectory: directory) runIn: spawner.
	self assert: result stdoutString asFileReference canonicalize equals: directory
]

{ #category : 'tests' }
SPShimIntegrationTest >> testEnvironmentIsInheritedAndCanBeOverridden [

	| result |
	result := ((self helper: #( 'env' 'SP_TEST_VARIABLE' )) environmentAt: 'SP_TEST_VARIABLE' put: 'çava') runIn: spawner.
	self assert: result stdoutString equals: 'çava'.
	result := (self helper: #( 'env' 'SP_TEST_HELPER' )) runIn: spawner.
	self assert: result stdoutString equals: self helperPath
]

{ #category : 'tests' }
SPShimIntegrationTest >> testExitCodeIsReported [

	| result |
	result := (self helper: #( 'exit' '3' )) runIn: spawner.
	self assert: result exitStatus equals: (SPExitStatus exitCode: 3)
]

{ #category : 'tests' }
SPShimIntegrationTest >> testImageKeepsRunningWhileWaitingForAChild [

	| ticks ticker |
	ticks := 0.
	ticker := [ [ ticks := ticks + 1. (Delay forMilliseconds: 10) wait ] repeat ] fork.
	[ (self helper: #( 'sleep' '300' )) runIn: spawner ] ensure: [ ticker terminate ].
	self assert: ticks > 10
]

{ #category : 'tests' }
SPShimIntegrationTest >> testInputReachesTheChildAndItsAnswerComesBack [

	| child |
	child := (self helper: #( 'echo' )) spawnIn: spawner.
	child stdin nextPutAllText: 'héllo'; close.
	self assert: child stdout text upToEnd equals: 'héllo'.
	self assert: child waitForExit isSuccess
]

{ #category : 'tests' }
SPShimIntegrationTest >> testKilledChildEnds [

	| child status |
	child := (self helper: #( 'sleep' '20000' )) spawnIn: spawner.
	child kill.
	status := child waitForExitFor: 10 seconds.
	self assert: status isNotNil.
	self deny: status isSuccess
]

{ #category : 'tests' }
SPShimIntegrationTest >> testLargeInputAndOutputPassWithoutStalling [

	| child megabyte echoed |
	megabyte := ByteArray new: 1048576 withAll: 120.
	child := (self helper: #( 'echo' )) spawnIn: spawner.
	[ child stdin nextPutAll: megabyte; close ] fork.
	echoed := child stdout upToEnd.
	self assert: echoed size equals: megabyte size.
	self assert: echoed equals: megabyte
]

{ #category : 'tests' }
SPShimIntegrationTest >> testLargeOutputOnBothStreamsIsFullyCollected [

	| result |
	result := (self helper: #( 'both' '1048576' )) runIn: spawner.
	self assert: result stdout size equals: 1048576.
	self assert: result stderr size equals: 1048576
]

{ #category : 'tests' }
SPShimIntegrationTest >> testLibraryHasTheExpectedVersion [

	SubProcessLibrary uniqueInstance ensureAbiVersion: SubProcessLibrary abiVersion.
	self
		should: [ SubProcessLibrary uniqueInstance ensureAbiVersion: SubProcessLibrary abiVersion + 1 ]
		raise: SPLibraryVersionMismatch
]

{ #category : 'tests' }
SPShimIntegrationTest >> testMergedStderrComesWithStdout [

	| result |
	result := (self helper: #( 'both' '3' )) mergeStderr runIn: spawner.
	self assert: result stdoutString equals: 'oooeee'.
	self assert: result stderr isEmpty
]

{ #category : 'tests' }
SPShimIntegrationTest >> testMissingProgramCannotBeSpawned [

	self
		should: [ (SPCommand program: '/no/such/program') runIn: spawner ]
		raise: SPSpawnFailed
		whoseDescriptionIncludes: '/no/such/program'
		description: 'the failure names the program'
]

{ #category : 'tests' }
SPShimIntegrationTest >> testReleasedChildKeepsRunning [

	| child |
	child := (self helper: #( 'sleep' '200' )) spawnIn: spawner.
	child release.
	self deny: child isAttached.
	self should: [ child waitForExit ] raise: SPInvalidHandle
]

{ #category : 'tests' }
SPShimIntegrationTest >> testRunWithTimeoutKillsAChildThatTakesTooLong [

	self
		should: [ (self helper: #( 'sleep' '20000' )) runWithTimeout: 100 milliSeconds in: spawner ]
		raise: SPTimeout
]

{ #category : 'tests' }
SPShimIntegrationTest >> testWritingToAChildThatEndedSignalsABrokenPipe [

	| child |
	child := (self helper: #( 'exit' '0' )) spawnIn: spawner.
	self
		should: [ child stdin nextPutAll: (ByteArray new: 1048576) ]
		raise: SPBrokenPipe
]

{ #category : 'tests' }
SPShimIntegrationTest >> testAReleasedChildIsCollectedOnceItHasEnded [
	"Nobody waits for a released child any more, so the library itself must, or it would stay a zombie"

	| library child collected |
	library := SubProcessLibrary uniqueInstance.
	child := (self helper: #( 'sleep' '50' )) spawnIn: spawner.
	child release.
	self assert: library releasedCount > 0.
	collected := false.
	200 timesRepeat: [
		collected ifFalse: [
			(Delay forMilliseconds: 10) wait.
			library collectReleased.
			collected := library releasedCount = 0 ] ].
	self assert: collected
]

{ #category : 'tests' }
SPShimIntegrationTest >> testManyChildrenTalkAtOnce [
	"Twelve children, each with one Pharo Process writing half a megabyte to it and another reading it back, all at the same time"

	| children payloads echoed done |
	children := (1 to: 12) collect: [ :index | (self helper: #( 'echo' )) spawnIn: spawner ].
	payloads := (1 to: 12) collect: [ :index | ByteArray new: 524288 withAll: index ].
	echoed := Array new: 12.
	done := Semaphore new.
	children doWithIndex: [ :child :index |
		[ child stdin nextPutAll: (payloads at: index); close ] fork.
		[
		echoed at: index put: child stdout upToEnd.
		done signal ] fork ].
	12 timesRepeat: [ self deny: (done waitTimeoutSeconds: 20) ].
	1 to: 12 do: [ :index | self assert: (echoed at: index) equals: (payloads at: index) ].
	children do: [ :each | self assert: each waitForExit isSuccess ]
]
