"
I am a Command: an immutable description of what to run — program, arguments, working directory, environment and Stream Wiring.

Every message that changes one of these answers a changed copy:

	((SPCommand program: 'git') arguments: #('status')) workingDirectory: '/my/repo'

The environment is inherited from the image unless #withoutInheritedEnvironment is sent; #environmentAt:put: adds or replaces single variables.
"
Class {
	#name : 'SPCommand',
	#superclass : 'Object',
	#instVars : [
		'program',
		'arguments',
		'workingDirectory',
		'environmentOverrides',
		'inheritsEnvironment',
		'stdinWiring',
		'stdoutWiring',
		'stderrWiring',
		'mergesStderr',
		'showsConsole'
	],
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPCommand class >> program: aString [

	^ self new setProgram: aString
]

{ #category : 'instance creation' }
SPCommand class >> shellCommand: aString [
	"A command line for the shell of the current platform. Shells differ: such a command is not portable."

	^ self shellCommand: aString platform: OSPlatform current
]

{ #category : 'instance creation' }
SPCommand class >> shellCommand: aString platform: aPlatform [

	^ (self program: aPlatform subprocessShellProgram) arguments: (aPlatform subprocessShellArgumentsFor: aString)
]

{ #category : 'accessing' }
SPCommand >> argumentVector [
	"What the program receives: by convention its own name comes first"

	^ { program } , arguments
]

{ #category : 'accessing' }
SPCommand >> arguments [

	^ arguments
]

{ #category : 'modifying' }
SPCommand >> arguments: aCollectionOfStrings [

	^ self changed: [ :command | command setArguments: aCollectionOfStrings asArray ]
]

{ #category : 'private' }
SPCommand >> changed: aBlock [

	| changed |
	changed := self copy.
	aBlock value: changed.
	^ changed
]

{ #category : 'modifying' }
SPCommand >> environmentAt: aName put: aValue [

	^ self changed: [ :command | command setEnvironmentAt: aName put: aValue ]
]

{ #category : 'accessing' }
SPCommand >> environmentFrom: inheritedVariables [
	"The complete environment of the Child Process as 'NAME=value' strings, given the variables of the image.
	nil means: exactly the environment of the image."

	| variables |
	(inheritsEnvironment and: [ environmentOverrides isEmpty ]) ifTrue: [ ^ nil ].
	variables := inheritsEnvironment
		             ifTrue: [ inheritedVariables copy ]
		             ifFalse: [ Dictionary new ].
	variables addAll: environmentOverrides.
	^ variables associations collect: [ :each | each key , '=' , each value ]
]

{ #category : 'testing' }
SPCommand >> hasPipedStderr [
	"Whether stderr reaches the image as a Stream of its own"

	^ stderrWiring isPipe and: [ mergesStderr not ]
]

{ #category : 'initialization' }
SPCommand >> initialize [

	super initialize.
	arguments := #(  ).
	environmentOverrides := Dictionary new.
	inheritsEnvironment := true.
	stdinWiring := stdoutWiring := stderrWiring := SPStreamWiring pipe.
	mergesStderr := false.
	showsConsole := false
]

{ #category : 'modifying' }
SPCommand >> mergeStderr [
	"stderr joins stdout; the stderr wiring no longer matters"

	^ self changed: [ :command | command setMergesStderr ]
]

{ #category : 'testing' }
SPCommand >> mergesStderr [

	^ mergesStderr
]

{ #category : 'copying' }
SPCommand >> postCopy [

	environmentOverrides := environmentOverrides copy
]

{ #category : 'printing' }
SPCommand >> printOn: aStream [

	self argumentVector do: [ :each | aStream << each ] separatedBy: [ aStream space ]
]

{ #category : 'accessing' }
SPCommand >> program [

	^ program
]

{ #category : 'running' }
SPCommand >> run [
	"Run me to my end, without input. Answer the Result. Only the active Pharo Process waits."

	^ self runIn: SPSpawner default
]

{ #category : 'running' }
SPCommand >> runChecked [
	"Like #run, but signal SPNonZeroExit unless I end with exit code 0"

	^ self runCheckedIn: SPSpawner default
]

{ #category : 'running' }
SPCommand >> runCheckedIn: aSpawner [

	| result |
	result := self runIn: aSpawner.
	result isSuccess ifFalse: [ SPNonZeroExit signalFor: self result: result ].
	^ result
]

{ #category : 'running' }
SPCommand >> runIn: aSpawner [

	^ (self spawnWithoutInputIn: aSpawner) result
]

{ #category : 'running' }
SPCommand >> runWithTimeout: aDuration [
	"Like #run, but if I am still running after aDuration, kill me and signal SPTimeout"

	^ self runWithTimeout: aDuration in: SPSpawner default
]

{ #category : 'running' }
SPCommand >> runWithTimeout: aDuration in: aSpawner [

	| child |
	child := self spawnWithoutInputIn: aSpawner.
	(child waitForExitFor: aDuration) ifNil: [
		child kill.
		SPTimeout
			signalFor: self
			after: aDuration
			stdout: child stdout nextAvailable
			stderr: child stderr nextAvailable ].
	^ child result
]

{ #category : 'initialization' }
SPCommand >> setArguments: anArray [

	arguments := anArray
]

{ #category : 'initialization' }
SPCommand >> setEnvironmentAt: aName put: aValue [

	environmentOverrides at: aName put: aValue
]

{ #category : 'initialization' }
SPCommand >> setInheritsEnvironment: aBoolean [

	inheritsEnvironment := aBoolean
]

{ #category : 'initialization' }
SPCommand >> setMergesStderr [

	mergesStderr := true
]

{ #category : 'initialization' }
SPCommand >> setProgram: aString [

	program := aString
]

{ #category : 'initialization' }
SPCommand >> setShowsConsole [

	showsConsole := true
]

{ #category : 'initialization' }
SPCommand >> setStderrWiring: aWiring [

	stderrWiring := aWiring
]

{ #category : 'initialization' }
SPCommand >> setStdinWiring: aWiring [

	stdinWiring := aWiring
]

{ #category : 'initialization' }
SPCommand >> setStdoutWiring: aWiring [

	stdoutWiring := aWiring
]

{ #category : 'initialization' }
SPCommand >> setWorkingDirectory: aPathString [

	workingDirectory := aPathString
]

{ #category : 'modifying' }
SPCommand >> showConsole [
	"Windows only: let the Child Process open a console window"

	^ self changed: [ :command | command setShowsConsole ]
]

{ #category : 'testing' }
SPCommand >> showsConsole [

	^ showsConsole
]

{ #category : 'running' }
SPCommand >> spawn [
	"Start me. Answer the Child Process, which is running in the background."

	^ self spawnIn: SPSpawner default
]

{ #category : 'running' }
SPCommand >> spawnIn: aSpawner [

	^ aSpawner spawn: self
]

{ #category : 'private' }
SPCommand >> spawnWithoutInputIn: aSpawner [

	| child |
	child := self spawnIn: aSpawner.
	child stdin close.
	^ child
]

{ #category : 'modifying' }
SPCommand >> stderr: aWiring [

	^ self changed: [ :command | command setStderrWiring: aWiring ]
]

{ #category : 'accessing' }
SPCommand >> stderrWiring [

	^ stderrWiring
]

{ #category : 'modifying' }
SPCommand >> stdin: aWiring [

	^ self changed: [ :command | command setStdinWiring: aWiring ]
]

{ #category : 'accessing' }
SPCommand >> stdinWiring [

	^ stdinWiring
]

{ #category : 'modifying' }
SPCommand >> stdout: aWiring [

	^ self changed: [ :command | command setStdoutWiring: aWiring ]
]

{ #category : 'accessing' }
SPCommand >> stdoutWiring [

	^ stdoutWiring
]

{ #category : 'modifying' }
SPCommand >> withoutInheritedEnvironment [

	^ self changed: [ :command | command setInheritsEnvironment: false ]
]

{ #category : 'accessing' }
SPCommand >> workingDirectory [
	"A path string, or nil for the working directory of the image"

	^ workingDirectory
]

{ #category : 'modifying' }
SPCommand >> workingDirectory: aPathOrFileReference [

	^ self changed: [ :command | command setWorkingDirectory: aPathOrFileReference asFileReference fullName ]
]
