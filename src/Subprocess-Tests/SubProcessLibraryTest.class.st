"
I test what SubProcessLibrary computes before it calls the Shim. Nothing here calls it, so I run on every platform, also without the library.
"
Class {
	#name : 'SubProcessLibraryTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SubProcessLibraryTest >> flagsOf: aCommand [

	^ SubProcessLibrary uniqueInstance flagsOf: aCommand
]

{ #category : 'running' }
SubProcessLibraryTest >> tool [

	^ SPXCommand program: 'tool'
]

{ #category : 'tests' }
SubProcessLibraryTest >> testAPlainCommandHasNoSpawnFlag [

	self assert: (self flagsOf: self tool) equals: 0
]

{ #category : 'tests' }
SubProcessLibraryTest >> testEverySettingAddsItsOwnSpawnFlag [

	self assert: (self flagsOf: (self tool mergeStderr; showConsole; passArgumentsVerbatim; yourself)) equals: 7
]

{ #category : 'tests' }
SubProcessLibraryTest >> testMergingStderrIsSpawnFlagOne [
	"SPX_MERGE_STDERR"

	self assert: (self flagsOf: (self tool mergeStderr; yourself)) equals: 1
]

{ #category : 'tests' }
SubProcessLibraryTest >> testPassingArgumentsVerbatimIsSpawnFlagFour [
	"SPX_VERBATIM_ARGUMENTS"

	self assert: (self flagsOf: (self tool passArgumentsVerbatim; yourself)) equals: 4
]

{ #category : 'tests' }
SubProcessLibraryTest >> testShowingTheConsoleIsSpawnFlagTwo [
	"SPX_SHOW_CONSOLE"

	self assert: (self flagsOf: (self tool showConsole; yourself)) equals: 2
]
