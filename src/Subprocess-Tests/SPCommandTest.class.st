Class {
	#name : 'SPCommandTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPCommandTest >> testArgumentVectorStartsWithTheProgram [

	| command |
	command := (SPCommand program: 'git') arguments: #( 'status' '--short' ).
	self assert: command argumentVector equals: #( 'git' 'status' '--short' )
]

{ #category : 'tests' }
SPCommandTest >> testByDefaultEveryStreamIsPipedAndNothingIsMerged [

	| command |
	command := SPCommand program: 'git'.
	self assert: command arguments isEmpty.
	self assert: command workingDirectory isNil.
	self assert: command stdinWiring equals: SPStreamWiring pipe.
	self assert: command stdoutWiring equals: SPStreamWiring pipe.
	self assert: command stderrWiring equals: SPStreamWiring pipe.
	self deny: command mergesStderr.
	self deny: command showsConsole
]

{ #category : 'tests' }
SPCommandTest >> testChangingACommandAnswersACopy [

	| original changed |
	original := SPCommand program: 'git'.
	changed := original arguments: #( 'status' ).
	self deny: changed identicalTo: original.
	self assert: original arguments isEmpty.
	self assert: changed arguments equals: #( 'status' ).
	self assert: changed program equals: 'git'
]

{ #category : 'tests' }
SPCommandTest >> testEnvironmentIsInheritedAsIsByDefault [

	| command |
	command := SPCommand program: 'git'.
	self assert: (command environmentFrom: { ('HOME' -> '/home/me') } asDictionary) isNil
]

{ #category : 'tests' }
SPCommandTest >> testEnvironmentOverridesAreAppliedOnTopOfTheInheritedOne [

	| command environment |
	command := ((SPCommand program: 'git')
		            environmentAt: 'LANG' put: 'C')
		           environmentAt: 'HOME' put: '/tmp'.
	environment := command environmentFrom: {
			               ('HOME' -> '/home/me').
			               ('PATH' -> '/bin') } asDictionary.
	self assert: environment asSet equals: #( 'HOME=/tmp' 'PATH=/bin' 'LANG=C' ) asSet
]

{ #category : 'tests' }
SPCommandTest >> testEnvironmentWithoutInheritanceHoldsOnlyTheOverrides [

	| command environment |
	command := ((SPCommand program: 'git') environmentAt: 'LANG' put: 'C') withoutInheritedEnvironment.
	environment := command environmentFrom: { ('HOME' -> '/home/me') } asDictionary.
	self assert: environment asArray equals: #( 'LANG=C' )
]

{ #category : 'tests' }
SPCommandTest >> testOptionsAreKeptWhenAnotherOneChanges [

	| command |
	command := ((((SPCommand program: 'git') workingDirectory: '/tmp') stdin: SPStreamWiring null)
		            stderr: SPStreamWiring inherit) mergeStderr showConsole.
	command := command arguments: #( 'log' ).
	self assert: command workingDirectory equals: '/tmp'.
	self assert: command stdinWiring equals: SPStreamWiring null.
	self assert: command stderrWiring equals: SPStreamWiring inherit.
	self assert: command mergesStderr.
	self assert: command showsConsole
]

{ #category : 'tests' }
SPCommandTest >> testShellCommandRunsThroughThePlatformShell [

	| unix windows |
	unix := SPCommand shellCommand: 'ls | wc -l' platform: UnixPlatform new.
	self assert: unix argumentVector equals: #( '/bin/sh' '-c' 'ls | wc -l' ).
	windows := SPCommand shellCommand: 'dir | more' platform: WinPlatform new.
	self assert: windows argumentVector equals: #( 'cmd.exe' '/c' 'chcp 65001>nul & dir | more' )
]

{ #category : 'tests' }
SPCommandTest >> testWorkingDirectoryAcceptsAFileReference [

	| command |
	command := (SPCommand program: 'git') workingDirectory: '/tmp' asFileReference.
	self assert: command workingDirectory equals: '/tmp'
]

{ #category : 'tests' }
SPCommandTest >> testChangingTheEnvironmentOfACopyLeavesTheOriginalAlone [

	| original changed inherited |
	inherited := { ('HOME' -> '/home/me') } asDictionary.
	original := (SPCommand program: 'git') environmentAt: 'LANG' put: 'C'.
	changed := original environmentAt: 'LANG' put: 'fr_FR'.
	changed := changed environmentAt: 'EDITOR' put: 'vi'.
	self assert: (original environmentFrom: inherited) asSet equals: #( 'HOME=/home/me' 'LANG=C' ) asSet.
	self assert: (changed environmentFrom: inherited) asSet equals: #( 'HOME=/home/me' 'LANG=fr_FR' 'EDITOR=vi' ) asSet
]
