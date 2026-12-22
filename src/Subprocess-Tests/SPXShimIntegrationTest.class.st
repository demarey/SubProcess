"
I test Subprocess end to end: real Child Processes spawned through the real Shim. The children are the test helper program built with the Shim; I am skipped unless the environment variable SPX_TEST_HELPER holds its path.
"
Class {
	#name : 'SPXShimIntegrationTest',
	#superclass : 'TestCase',
	#instVars : [
		'spawner',
		'files'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'accessing' }
SPXShimIntegrationTest class >> defaultTimeLimit [

	^ 30 seconds
]

{ #category : 'running' }
SPXShimIntegrationTest >> helper: arguments [
	"A Command running the test helper program"

	^ (SPXCommand program: self helperPath) arguments: arguments
]

{ #category : 'running' }
SPXShimIntegrationTest >> helperPath [

	^ OSEnvironment current at: 'SPX_TEST_HELPER' ifAbsent: [ self skip: 'SPX_TEST_HELPER is not set' ]
]

{ #category : 'running' }
SPXShimIntegrationTest >> setUp [

	super setUp.
	self helperPath.
	files := OrderedCollection new.
	spawner := SPXSpawner backend: SPXSubprocessLibrary uniqueInstance poller: SPXPoller new
]

{ #category : 'running' }
SPXShimIntegrationTest >> tearDown [

	spawner ifNotNil: [ spawner releaseChildren ].
	files ifNotNil: [ files do: [ :each | each ensureDelete ] ].
	super tearDown
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testAMissingLibraryIsSignalledAlsoOnceTheShimIsLoaded [
	"When the VM cannot open a library, it looks its functions up in the libraries it has loaded already"

	SPXSubprocessLibrary uniqueInstance ensureCompatible.
	self should: [ SPXMissingLibrary uniqueInstance ensureCompatible ] raise: SPXLibraryNotFound
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testArgumentsReachTheChildUnchanged [

	| result |
	result := (self helper: #( 'args' 'two words' '' 'été "quoted"' )) runIn: spawner.
	self assert: result stdoutString equals: '[two words][][été "quoted"]'
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testCallbacksReceiveTheOutputAndTheExit [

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
SPXShimIntegrationTest >> testChildRunsInTheGivenWorkingDirectory [

	| directory result |
	directory := FileLocator temp asFileReference resolve canonicalize.
	result := ((self helper: #( 'cwd' )) workingDirectory: directory) runIn: spawner.
	self assert: result stdoutString asFileReference canonicalize equals: directory
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testEnvironmentIsInheritedAndCanBeOverridden [

	| result |
	result := ((self helper: #( 'env' 'SPX_TEST_VARIABLE' )) environmentAt: 'SPX_TEST_VARIABLE' put: 'çava') runIn: spawner.
	self assert: result stdoutString equals: 'çava'.
	result := (self helper: #( 'env' 'SPX_TEST_HELPER' )) runIn: spawner.
	self assert: result stdoutString equals: self helperPath
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testExitCodeIsReported [

	| result |
	result := (self helper: #( 'exit' '3' )) runIn: spawner.
	self assert: result exitStatus equals: (SPXExitStatus exitCode: 3)
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testImageKeepsRunningWhileWaitingForAChild [

	| ticks ticker |
	ticks := 0.
	ticker := [ [ ticks := ticks + 1. (Delay forMilliseconds: 10) wait ] repeat ] fork.
	[ (self helper: #( 'sleep' '300' )) runIn: spawner ] ensure: [ ticker terminate ].
	self assert: ticks > 10
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testInputReachesTheChildAndItsAnswerComesBack [

	| child |
	child := (self helper: #( 'echo' )) spawnIn: spawner.
	child stdin nextPutAllText: 'héllo'; close.
	self assert: child stdout text upToEnd equals: 'héllo'.
	self assert: child waitForExit isSuccess
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testKilledChildEnds [

	| child status |
	child := (self helper: #( 'sleep' '20000' )) spawnIn: spawner.
	child kill.
	status := child waitForExitFor: 10 seconds.
	self assert: status isNotNil.
	self deny: status isSuccess
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testLargeInputAndOutputPassWithoutStalling [

	| child megabyte echoed |
	megabyte := ByteArray new: 1048576 withAll: 120.
	child := (self helper: #( 'echo' )) spawnIn: spawner.
	[ child stdin nextPutAll: megabyte; close ] fork.
	echoed := child stdout upToEnd.
	self assert: echoed size equals: megabyte size.
	self assert: echoed equals: megabyte
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testLargeOutputOnBothStreamsIsFullyCollected [

	| result |
	result := (self helper: #( 'both' '1048576' )) runIn: spawner.
	self assert: result stdout size equals: 1048576.
	self assert: result stderr size equals: 1048576
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testLibraryHasTheExpectedVersion [

	SPXSubprocessLibrary uniqueInstance ensureAbiVersion: SPXSubprocessLibrary abiVersion.
	self
		should: [ SPXSubprocessLibrary uniqueInstance ensureAbiVersion: SPXSubprocessLibrary abiVersion + 1 ]
		raise: SPXLibraryVersionMismatch
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testMergedStderrComesWithStdout [

	| result |
	result := (self helper: #( 'both' '3' )) mergeStderr runIn: spawner.
	self assert: result stdoutString equals: 'oooeee'.
	self assert: result stderr isEmpty
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testMissingProgramCannotBeSpawned [

	self
		should: [ (SPXCommand program: '/no/such/program') runIn: spawner ]
		raise: SPXSpawnFailed
		whoseDescriptionIncludes: '/no/such/program'
		description: 'the failure names the program'
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testReleasedChildKeepsRunning [

	| child |
	child := (self helper: #( 'sleep' '200' )) spawnIn: spawner.
	child release.
	self deny: child isAttached.
	self should: [ child waitForExit ] raise: SPXInvalidHandle
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testRunWithTimeoutKillsAChildThatTakesTooLong [

	self
		should: [ (self helper: #( 'sleep' '20000' )) runWithTimeout: 100 milliSeconds in: spawner ]
		raise: SPXTimeout
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testWritingToAChildThatEndedSignalsABrokenPipe [

	| child |
	child := (self helper: #( 'exit' '0' )) spawnIn: spawner.
	self
		should: [ child stdin nextPutAll: (ByteArray new: 1048576) ]
		raise: SPXBrokenPipe
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testAReleasedChildIsCollectedOnceItHasEnded [
	"Nobody waits for a released child any more, so the library itself must, or it would stay a zombie"

	| library child collected |
	library := SPXSubprocessLibrary uniqueInstance.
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
SPXShimIntegrationTest >> testManyChildrenTalkAtOnce [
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

{ #category : 'tests' }
SPXShimIntegrationTest >> testAKilledChildWasStoppedAndAnExitingOneWasNot [

	| killed exiting |
	killed := (self helper: #( 'sleep' '20000' )) spawnIn: spawner.
	exiting := (self helper: #( 'exit' '3' )) spawnIn: spawner.
	killed kill.
	killed waitForExit.
	exiting waitForExit.
	self assert: killed wasStopped.
	self deny: exiting wasStopped
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testRunInOneLine [

	| result |
	result := SPXCommand run: { self helperPath. 'exit'. '3' }.
	self assert: result exitStatus exitCode equals: 3
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testRunCheckedInOneLine [

	self assert: (SPXCommand runChecked: { self helperPath. 'exit'. '0' }) isSuccess.
	self should: [ SPXCommand runChecked: { self helperPath. 'exit'. '3' } ] raise: SPXNonZeroExit
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testRunShellCommandInOneLine [

	| result |
	result := SPXCommand runShellCommand: '"' , self helperPath , '" args "x y" && "' , self helperPath , '" exit 3'.
	self assert: result stdoutString equals: '[x y]'.
	self assert: result exitStatus exitCode equals: 3
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testSpawnInOneLine [

	| child |
	child := SPXCommand spawn: { self helperPath. 'echo' }.
	child stdin nextPutAllText: 'hello'; close.
	self assert: child stdout text upToEnd equals: 'hello'.
	self assert: child waitForExit isSuccess
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testShellCommandHandsQuotesToTheShellAsTheyAre [

	| result |
	result := (SPXCommand shellCommand: '"' , self helperPath , '" args "x y"') runIn: spawner.
	self assert: result stdoutString equals: '[x y]'
]

{ #category : 'running' }
SPXShimIntegrationTest >> fileNamed: aString [
	"A file in the temporary directory, removed by the teardown"

	| file |
	file := FileLocator temp asFileReference / aString.
	file ensureDelete.
	files add: file.
	^ file
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testStdoutWiredToAFileIsWrittenThere [

	| file result |
	file := self fileNamed: 'spx-stdout.txt'.
	file writeStreamDo: [ :stream | stream nextPutAll: 'previous contents' ].
	result := ((self helper: #( 'out' '5' )) stdoutTo: file) runIn: spawner.
	self assert: result isSuccess.
	self assert: result stdout isEmpty.
	self assert: file contents equals: 'ooooo'
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testStderrWiredToAFileIsWrittenThere [

	| file result |
	file := self fileNamed: 'spx-stderr.txt'.
	result := ((self helper: #( 'both' '2' )) stderrTo: file fullName) runIn: spawner.
	self assert: result stdoutString equals: 'oo'.
	self assert: result stderr isEmpty.
	self assert: file contents equals: 'ee'
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testMergedStderrFollowsStdoutIntoItsFile [

	| file |
	file := self fileNamed: 'spx-merged.txt'.
	((self helper: #( 'both' '2' )) stdoutTo: file; mergeStderr; yourself) runIn: spawner.
	self assert: file contents equals: 'ooee'
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testStdinWiredToAFileIsReadFromIt [

	| file result |
	file := self fileNamed: 'spx-stdin.txt'.
	file writeStreamDo: [ :stream | stream nextPutAll: 'hello' ].
	result := ((self helper: #( 'echo' )) stdinFrom: file) runIn: spawner.
	self assert: result stdoutString equals: 'hello'
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testARelativePathIsRelativeToTheImageNotToTheWorkingDirectory [

	| name file |
	name := 'spx-relative.txt'.
	file := FileSystem workingDirectory / name.
	file ensureDelete.
	files add: file.
	((self helper: #( 'out' '2' ))
		 workingDirectory: FileLocator temp asFileReference;
		 stdoutTo: name;
		 yourself) runIn: spawner.
	self assert: file contents equals: 'oo'
]

{ #category : 'tests - files' }
SPXShimIntegrationTest >> testAMissingStdinFileFailsTheSpawnAndIsNamed [

	| file |
	file := self fileNamed: 'spx-missing.txt'.
	self
		should: [ ((self helper: #( 'echo' )) stdinFrom: file) runIn: spawner ]
		raise: SPXSpawnFailed
		whoseDescriptionIncludes: file fullName
		description: 'the failure names the file'
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testAMissingWorkingDirectoryFailsTheSpawnAndIsNamed [

	| missing |
	missing := self fileNamed: 'spx-missing-directory'.
	self
		should: [ ((self helper: #( 'cwd' )) workingDirectory: missing) runIn: spawner ]
		raise: SPXSpawnFailed
		whoseDescriptionIncludes: 'the working directory ' , missing fullName , ' does not exist'
		description: 'the failure blames the directory, not the program'
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testAMissingProgramIsStillBlamedWhenTheWorkingDirectoryExists [

	self
		should: [ ((SPXCommand program: '/no/such/program') workingDirectory: FileLocator temp) runIn: spawner ]
		raise: SPXSpawnFailed
		withExceptionDo: [ :error |
			self assert: (error messageText beginsWith: '/no/such/program: ').
			self deny: (error messageText includesSubstring: 'working directory') ]
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testFileReferencesReachTheChildAsPaths [

	| result directory |
	directory := FileLocator temp asFileReference.
	result := (SPXCommand program: self helperPath asFileReference arguments: { 'args'. directory }) runIn: spawner.
	self assert: result stdoutString equals: '[' , directory fullName , ']'
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testALargeInputOfACommandComesBackFromTheChild [

	| megabyte result |
	megabyte := ByteArray new: 1048576 withAll: 120.
	result := ((self helper: #( 'echo' )) input: megabyte) runWithTimeout: 20 seconds in: spawner.
	self assert: result stdout size equals: megabyte size.
	self assert: result stdout equals: megabyte
]

{ #category : 'tests' }
SPXShimIntegrationTest >> testAChildThatEndsWithoutReadingItsInputStillHasAResult [

	| result |
	result := ((self helper: #( 'exit' '3' )) input: (ByteArray new: 1048576)) runWithTimeout: 20 seconds in: spawner.
	self assert: result exitStatus exitCode equals: 3
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> outputOfAChildThatWrites: aString [

	| output |
	OSEnvironment current
		setEnv: 'SPX_TEST_TEXT'
		value: aString
		during: [ output := SPXCommand outputOf: { self helperPath. 'env'. 'SPX_TEST_TEXT' } ].
	^ output
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testOutputOfAnswersTheTextWithoutItsLastLineEnd [

	self assert: (self outputOfAChildThatWrites: 'été') equals: 'été'.
	self assert: (self outputOfAChildThatWrites: 'one' , String lf , 'two' , String lf) equals: 'one' , String lf , 'two'
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testOutputOfSignalsANonZeroExit [

	self should: [ SPXCommand outputOf: { self helperPath. 'exit'. '3' } ] raise: SPXNonZeroExit
]

{ #category : 'tests - one-liners' }
SPXShimIntegrationTest >> testACommandLineGivenToRunFailsShowingTheArrayToWrite [

	self
		should: [ SPXCommand run: 'spx-no-such-program status' ]
		raise: SPXSpawnFailed
		whoseDescriptionIncludes: '#(''spx-no-such-program'' ''status'')'
		description: 'the failure shows what to write'
]
