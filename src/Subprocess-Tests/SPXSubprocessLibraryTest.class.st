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
