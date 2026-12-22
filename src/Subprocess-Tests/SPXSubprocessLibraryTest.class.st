"
I test what SPXSubprocessLibrary computes before it calls the Shim. Nothing here calls it, so I run on every platform, also without the library.
"
Class {
	#name : 'SPXSubprocessLibraryTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPXSubprocessLibraryTest >> flagsOf: aCommand [

	^ SPXSubprocessLibrary uniqueInstance flagsOf: aCommand
]

{ #category : 'running' }
SPXSubprocessLibraryTest >> tool [

	^ SPXCommand program: 'tool'
]

{ #category : 'tests' }
SPXSubprocessLibraryTest >> testAPlainCommandHasNoSpawnFlag [

	self assert: (self flagsOf: self tool) equals: 0
]

{ #category : 'tests' }
SPXSubprocessLibraryTest >> testEverySettingAddsItsOwnSpawnFlag [

	self assert: (self flagsOf: (self tool mergeStderr; showConsole; passArgumentsVerbatim; yourself)) equals: 7
]

{ #category : 'tests' }
SPXSubprocessLibraryTest >> testMergingStderrIsSpawnFlagOne [
	"SPX_MERGE_STDERR"

	self assert: (self flagsOf: (self tool mergeStderr; yourself)) equals: 1
]

{ #category : 'tests' }
SPXSubprocessLibraryTest >> testPassingArgumentsVerbatimIsSpawnFlagFour [
	"SPX_VERBATIM_ARGUMENTS"

	self assert: (self flagsOf: (self tool passArgumentsVerbatim; yourself)) equals: 4
]

{ #category : 'tests' }
SPXSubprocessLibraryTest >> testShowingTheConsoleIsSpawnFlagTwo [
	"SPX_SHOW_CONSOLE"

	self assert: (self flagsOf: (self tool showConsole; yourself)) equals: 2
]

{ #category : 'tests - finding the library' }
SPXSubprocessLibraryTest >> testALibraryNextToTheImageIsUsedByItsPath [
	"It overrides the one the VM ships, so that a library built locally can be tried"

	| directory |
	directory := FileSystem memory root.
	(directory / 'libspx_subprocess.dylib') writeStreamDo: [ :stream | stream nextPutAll: 'built here' ].
	self
		assert: (SPXSubprocessLibrary uniqueInstance libraryNamed: 'libspx_subprocess.dylib' in: directory)
		equals: (directory / 'libspx_subprocess.dylib') fullName
]

{ #category : 'tests - finding the library' }
SPXSubprocessLibraryTest >> testWithoutALibraryNextToTheImageTheVMFindsItsOwn [

	self
		assert: (SPXSubprocessLibrary uniqueInstance libraryNamed: 'libspx_subprocess.dylib' in: FileSystem memory root)
		equals: 'libspx_subprocess.dylib'
]

{ #category : 'tests - finding the library' }
SPXSubprocessLibraryTest >> testAMissingLibraryIsSignalledWithWhatToDo [

	self
		should: [ SPXMissingLibrary uniqueInstance ensureCompatible ]
		raise: SPXLibraryNotFound
		withExceptionDo: [ :error |
			self assert: (error messageText includesSubstring: 'spx_missing').
			self assert: (error messageText includesSubstring: 'Pharo VM that ships it') ]
]

{ #category : 'tests - finding the library' }
SPXSubprocessLibraryTest >> testALibraryThatCannotBeOpenedIsNotSaidToBeAbsent [

	| file |
	file := FileReference newTempFilePrefix: 'spx_unusable' suffix: '.dll'.
	file writeStreamDo: [ :stream | stream nextPutAll: 'not a library' ].
	[
	self
		should: [ SPXLibraryNotFound signalFor: file fullName because: (Error new messageText: 'the reason') ]
		raise: SPXLibraryNotFound
		withExceptionDo: [ :error |
			self assert: (error messageText includesSubstring: 'the file exists').
			self assert: (error messageText includesSubstring: 'the reason').
			self deny: (error messageText includesSubstring: 'neither next to the image') ] ] ensure: [ file ensureDelete ]
]
