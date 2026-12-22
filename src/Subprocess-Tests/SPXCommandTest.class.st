Class {
	#name : 'SPXCommandTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXCommandTest >> testArgumentVectorStartsWithTheProgram [

	| command |
	command := (SPXCommand program: 'git') arguments: #( 'status' '--short' ).
	self assert: command argumentVector equals: #( 'git' 'status' '--short' )
]

{ #category : 'tests' }
SPXCommandTest >> testByDefaultEveryStreamIsPipedAndNothingIsMerged [

	| command |
	command := SPXCommand program: 'git'.
	self assert: command arguments isEmpty.
	self assert: command workingDirectory isNil.
	self assert: command stdinWiring equals: SPXStreamWiring pipe.
	self assert: command stdoutWiring equals: SPXStreamWiring pipe.
	self assert: command stderrWiring equals: SPXStreamWiring pipe.
	self deny: command mergesStderr.
	self deny: command showsConsole.
	self deny: command passesArgumentsVerbatim
]

{ #category : 'tests' }
SPXCommandTest >> testConfiguringACommandChangesIt [

	| command |
	command := SPXCommand program: 'git'.
	command arguments: #( 'status' ).
	self assert: command arguments equals: #( 'status' )
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentIsInheritedAsIsByDefault [

	| command |
	command := SPXCommand program: 'git'.
	self assert: (command environmentFrom: { ('HOME' -> '/home/me') } asDictionary) isNil
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentOverridesAreAppliedOnTopOfTheInheritedOne [

	| command environment |
	command := ((SPXCommand program: 'git')
		            environmentAt: 'LANG' put: 'C')
		           environmentAt: 'HOME' put: '/tmp'.
	environment := command environmentFrom: {
			               ('HOME' -> '/home/me').
			               ('PATH' -> '/bin') } asDictionary.
	self assert: environment asSet equals: #( 'HOME=/tmp' 'PATH=/bin' 'LANG=C' ) asSet
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentWithoutAVariableLeavesItOut [

	| command environment |
	command := (SPXCommand program: 'git') withoutEnvironmentVariable: 'PHARO_WINDOW_DRIVER'; yourself.
	environment := command environmentFrom: {
			               ('HOME' -> '/home/me').
			               ('PHARO_WINDOW_DRIVER' -> 'OSGtkDriver') } asDictionary.
	self assert: environment asArray equals: #( 'HOME=/home/me' ).
	self assert: command removedEnvironmentVariables asArray equals: #( 'PHARO_WINDOW_DRIVER' )
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentWithoutAVariableStillTakesItsOverride [

	| command |
	command := (SPXCommand program: 'git')
		           withoutEnvironmentVariable: 'LANG';
		           environmentAt: 'LANG' put: 'C';
		           yourself.
	self
		assert: (command environmentFrom: { ('LANG' -> 'fr_FR') } asDictionary) asArray
		equals: #( 'LANG=C' )
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentWithoutAVariableTheImageHasNot [

	| command |
	command := (SPXCommand program: 'git') withoutEnvironmentVariable: 'PHARO_WINDOW_DRIVER'; yourself.
	self
		assert: (command environmentFrom: { ('HOME' -> '/home/me') } asDictionary) asArray
		equals: #( 'HOME=/home/me' )
]

{ #category : 'tests' }
SPXCommandTest >> testEnvironmentWithoutInheritanceHoldsOnlyTheOverrides [

	| command environment |
	command := ((SPXCommand program: 'git') environmentAt: 'LANG' put: 'C') withoutInheritedEnvironment.
	environment := command environmentFrom: { ('HOME' -> '/home/me') } asDictionary.
	self assert: environment asArray equals: #( 'LANG=C' )
]

{ #category : 'tests' }
SPXCommandTest >> testShellCommandRunsThroughThePlatformShell [

	| unix windows |
	unix := SPXCommand shellCommand: 'ls | wc -l' platform: UnixPlatform new.
	self assert: unix argumentVector equals: #( '/bin/sh' '-c' 'ls | wc -l' ).
	self deny: unix passesArgumentsVerbatim.
	windows := SPXCommand shellCommand: 'dir | more' platform: WinPlatform new.
	self assert: windows argumentVector equals: #( 'cmd.exe' '/d' '/s' '/c' '"chcp 65001>nul & dir | more"' )
]

{ #category : 'tests' }
SPXCommandTest >> testShellCommandReachesCmdUnquotedOnWindows [
	"cmd.exe does not parse its command line like the C runtime: quoting for it would put a backslash before every double quote"

	self assert: (SPXCommand shellCommand: 'dir "C:\Program Files"' platform: WinPlatform new) passesArgumentsVerbatim
]

{ #category : 'tests' }
SPXCommandTest >> testWorkingDirectoryAcceptsAFileReference [

	| command |
	command := (SPXCommand program: 'git') workingDirectory: '/tmp' asFileReference.
	self assert: command workingDirectory equals: '/tmp' asFileReference fullName
]

{ #category : 'tests' }
SPXCommandTest >> testChangingACopyLeavesTheOriginalAlone [

	| original changed inherited |
	inherited := { ('HOME' -> '/home/me') } asDictionary.
	original := (SPXCommand program: 'git')
		            arguments: #( 'status' );
		            environmentAt: 'LANG' put: 'C';
		            yourself.
	changed := original copy
		           arguments: #( 'log' );
		           environmentAt: 'LANG' put: 'fr_FR';
		           environmentAt: 'EDITOR' put: 'vi';
		           withoutEnvironmentVariable: 'HOME';
		           yourself.
	self assert: original arguments equals: #( 'status' ).
	self assert: (original environmentFrom: inherited) asSet equals: #( 'HOME=/home/me' 'LANG=C' ) asSet.
	self assert: changed arguments equals: #( 'log' ).
	self assert: original removedEnvironmentVariables isEmpty.
	self assert: (changed environmentFrom: inherited) asSet equals: #( 'LANG=fr_FR' 'EDITOR=vi' ) asSet
]

{ #category : 'tests' }
SPXCommandTest >> testChangingTheGivenArgumentsLaterLeavesTheCommandAlone [

	| given command |
	given := Array with: 'status'.
	command := (SPXCommand program: 'git') arguments: given.
	given at: 1 put: 'push'.
	self assert: command arguments equals: #( 'status' )
]

{ #category : 'tests' }
SPXCommandTest >> testChangingTheAnsweredArgumentsLeavesTheCommandAlone [

	| command |
	command := (SPXCommand program: 'git') arguments: (Array with: 'status').
	command arguments at: 1 put: 'push'.
	self assert: command arguments equals: #( 'status' )
]

{ #category : 'tests' }
SPXCommandTest >> testAProgramCanBeGivenWithItsArguments [

	| command |
	command := SPXCommand program: 'git' arguments: #( 'status' '--short' ).
	self assert: command program equals: 'git'.
	self assert: command arguments equals: #( 'status' '--short' ).
	self assert: command argumentVector equals: #( 'git' 'status' '--short' )
]

{ #category : 'tests - one-liners' }
SPXCommandTest >> testAOneLinerTakesTheProgramFollowedByItsArguments [

	self
		assert: (SPXCommand commandFor: #( 'git' 'status' '--short' )) argumentVector
		equals: #( 'git' 'status' '--short' ).
	self
		assert: (SPXCommand commandFor: (OrderedCollection with: 'git' with: 'status')) argumentVector
		equals: #( 'git' 'status' )
]

{ #category : 'tests - one-liners' }
SPXCommandTest >> testAOneLinerTakesAProgramAloneAsAStringWithoutSplittingIt [

	self assert: (SPXCommand commandFor: 'git status') argumentVector equals: #( 'git status' ).
	self assert: (SPXCommand commandFor: #ls) argumentVector equals: #( 'ls' )
]

{ #category : 'tests - one-liners' }
SPXCommandTest >> testAOneLinerWithoutAProgramIsRefused [

	self should: [ SPXCommand commandFor: #(  ) ] raise: SPXError.
	self should: [ SPXCommand commandFor: '' ] raise: SPXError
]

{ #category : 'tests - files' }
SPXCommandTest >> testEachStreamCanBeWiredToAFile [

	| command |
	command := (SPXCommand program: 'sort')
		           stdinFrom: '/data/in.txt';
		           stdoutTo: '/data/out.txt' asFileReference;
		           stderrTo: '/data/err.txt';
		           yourself.
	self assert: command stdinWiring equals: (SPXStreamWiring file: '/data/in.txt').
	self assert: command stdoutWiring equals: (SPXStreamWiring file: '/data/out.txt').
	self assert: command stderrWiring equals: (SPXStreamWiring file: '/data/err.txt')
]

{ #category : 'tests - files' }
SPXCommandTest >> testAFileWiringNamesTheShimTheAbsolutePathOfItsFile [

	self assert: (SPXStreamWiring file: 'out.txt') shimPath equals: 'out.txt' asFileReference fullName.
	self assert: (SPXStreamWiring file: 'out.txt') shimCode equals: 3
]

{ #category : 'tests - files' }
SPXCommandTest >> testOtherWiringsNameNoFile [

	self assert: SPXStreamWiring pipe shimPath isNil.
	self assert: SPXStreamWiring inherit shimPath isNil.
	self assert: SPXStreamWiring null shimPath isNil
]

{ #category : 'tests - files' }
SPXCommandTest >> testFileWiringsAreEqualForTheSameFileOnly [

	self assert: (SPXStreamWiring file: '/a.txt') equals: (SPXStreamWiring file: '/a.txt' asFileReference).
	self assert: (SPXStreamWiring file: '/a.txt') hash equals: (SPXStreamWiring file: '/a.txt' asFileReference) hash.
	self deny: (SPXStreamWiring file: '/a.txt') equals: (SPXStreamWiring file: '/b.txt').
	self deny: (SPXStreamWiring file: '/a.txt') equals: SPXStreamWiring pipe
]

{ #category : 'tests - files' }
SPXCommandTest >> testItsSummaryShowsTheFilesOfItsStreamsAsAShellWould [

	| command |
	command := (SPXCommand program: 'sort' arguments: #( '-r' ))
		           stdinFrom: '/data/in.txt';
		           stdoutTo: '/data/out.txt';
		           stderrTo: '/data/err.txt';
		           yourself.
	self
		assert: command summary
		equals: 'sort < ' , (self pathOf: '/data/in.txt') , ' > ' , (self pathOf: '/data/out.txt') , ' 2> ' , (self pathOf: '/data/err.txt').
	self assert: (SPXCommand program: 'sort') summary equals: 'sort'
]

{ #category : 'tests - files' }
SPXCommandTest >> testItsSummaryShowsMergedStderrAfterTheFileOfStdout [

	| command |
	command := (SPXCommand program: 'make')
		           stdoutTo: '/data/build.log';
		           stderrTo: '/data/ignored.log';
		           mergeStderr;
		           yourself.
	self assert: command summary equals: 'make > ' , (self pathOf: '/data/build.log') , ' 2>&1'
]

{ #category : 'private' }
SPXCommandTest >> pathOf: aString [
	"The absolute path of a file as the platform writes it: on Windows, with a drive and backslashes"

	^ aString asFileReference fullName
]

{ #category : 'tests - working directory' }
SPXCommandTest >> testAMissingWorkingDirectoryHasAnErrorMessage [

	| missing |
	missing := FileReference newTempFilePrefix: 'spx-missing' suffix: ''.
	self
		assert: ((SPXCommand program: 'git') workingDirectory: missing) workingDirectoryErrorMessage
		equals: 'the working directory ' , missing fullName , ' does not exist'
]

{ #category : 'tests - working directory' }
SPXCommandTest >> testAWorkingDirectoryThatIsAFileHasAnErrorMessage [

	| file |
	file := FileReference newTempFilePrefix: 'spx-file' suffix: '.txt'.
	file writeStreamDo: [ :stream | stream nextPutAll: 'not a directory' ].
	[
	self
		assert: ((SPXCommand program: 'git') workingDirectory: file) workingDirectoryErrorMessage
		equals: 'the working directory ' , file fullName , ' is not a directory' ] ensure: [ file ensureDelete ]
]

{ #category : 'tests - working directory' }
SPXCommandTest >> testAnExistingWorkingDirectoryOrNoneHasNoErrorMessage [

	self assert: (SPXCommand program: 'git') workingDirectoryErrorMessage isNil.
	self assert: ((SPXCommand program: 'git') workingDirectory: FileLocator temp) workingDirectoryErrorMessage isNil
]

{ #category : 'tests - given values' }
SPXCommandTest >> testFileReferencesCanBeArguments [

	| file command |
	file := '/data/in.txt' asFileReference.
	command := (SPXCommand program: 'head') arguments: { '-n'. #symbol. file. FileLocator temp }.
	self
		assert: command arguments
		equals: { '-n'. 'symbol'. file fullName. FileLocator temp fullName }
]

{ #category : 'tests - given values' }
SPXCommandTest >> testTheProgramCanBeAFileReference [

	| file |
	file := '/usr/bin/git' asFileReference.
	self assert: (SPXCommand program: file) program equals: file fullName.
	self assert: (SPXCommand commandFor: { file. 'status' }) argumentVector equals: { file fullName. 'status' }.
	self assert: (SPXCommand commandFor: file) argumentVector equals: { file fullName }
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAnEnvironmentVariableCanBeAFileReference [

	| file command |
	file := '/data' asFileReference.
	command := (SPXCommand program: 'tool')
		           withoutInheritedEnvironment;
		           environmentAt: 'DATA' put: file;
		           yourself.
	self
		assert: (command environmentFrom: Dictionary new) asArray
		equals: { 'DATA=' , file fullName }
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAValueThatIsNeitherAStringNorAFileReferenceFailsWhereItIsGiven [

	| command |
	command := SPXCommand program: 'git'.
	self assertRefused: [ command arguments: { 'status'. nil } ] saying: 'nil is neither a string nor a file reference'.
	self assertRefused: [ command arguments: #( '-n' 5 ) ] saying: '5 is neither a string nor a file reference'.
	self assertRefused: [ command environmentAt: 'PORT' put: 8080 ] saying: '8080 is neither'.
	self assertRefused: [ SPXCommand program: nil ] saying: 'nil is neither'
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAStringIsNotTakenForTheCollectionOfArguments [

	self assertRefused: [ (SPXCommand program: 'echo') arguments: 'hello' ] saying: '#(''hello'')'
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAnEmptyProgramIsRefused [

	self should: [ SPXCommand program: '' ] raise: SPXError
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAStringIsRefusedAsAStreamWiringWithWhatToSend [

	| command |
	command := SPXCommand program: 'cat'.
	self assertRefused: [ command stdin: 'in.txt' ] saying: 'stdinFrom:'.
	self assertRefused: [ command stdout: 'out.txt' ] saying: 'stdoutTo:'.
	self assertRefused: [ command stderr: 'err.txt' ] saying: 'stderrTo:'
]

{ #category : 'private' }
SPXCommandTest >> assertRefused: aBlock saying: aString [

	self should: aBlock raise: SPXError whoseDescriptionIncludes: aString description: 'the error says what to write'
]

{ #category : 'tests - given values' }
SPXCommandTest >> testANumberIsRefusedAsInput [

	self assertRefused: [ (SPXCommand program: 'cat') input: 5 ] saying: 'a string or a ByteArray'
]

{ #category : 'tests - given values' }
SPXCommandTest >> testATextGivenToStdinIsRefusedMentioningInput [

	self assertRefused: [ (SPXCommand program: 'cat') stdin: 'some text' ] saying: 'input:'
]

{ #category : 'tests - given values' }
SPXCommandTest >> testWhatIsNeitherAStringNorBytesIsRefusedAsInput [

	{ 'data.txt' asFileReference. FileLocator home. nil } do: [ :each |
		self assertRefused: [ (SPXCommand program: 'cat') input: each ] saying: 'stdinFrom:' ]
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAProgramThatLooksLikeACommandLineHasAHint [

	self assert: ((SPXCommand program: 'git status') commandLineHint includesSubstring: '#(''git'' ''status'')').
	self assert: ((SPXCommand program: 'ls /tmp | wc') commandLineHint includesSubstring: 'runShellCommand:')
]

{ #category : 'tests - given values' }
SPXCommandTest >> testAProgramThatDoesNotLookLikeACommandLineHasNoHint [

	#( 'git' ' ' '/Applications/My App/tool' './my tool' 'C:\Program Files\tool.exe' ) do: [ :each |
		self assert: (SPXCommand program: each) commandLineHint equals: '' ].
	self assert: (SPXCommand program: 'my tool' arguments: #( 'a' )) commandLineHint equals: ''
]
