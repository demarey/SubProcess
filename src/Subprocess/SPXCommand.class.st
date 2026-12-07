"
I am a Command: an immutable description of what to run — program, arguments, working directory, environment and Stream Wiring.

Every message that changes one of these answers a changed copy:

	((SPXCommand program: 'git') arguments: #('status')) workingDirectory: '/my/repo'

The environment is inherited from the image unless #withoutInheritedEnvironment is sent; #environmentAt:put: adds or replaces single variables.
"
Class {
	#name : 'SPXCommand',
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
SPXCommand class >> program: aString [

	^ self new setProgram: aString
]

{ #category : 'instance creation' }
SPXCommand class >> shellCommand: aString [
	"A command line for the shell of the current platform. Shells differ: such a command is not portable."

	^ self shellCommand: aString platform: OSPlatform current
]

{ #category : 'instance creation' }
SPXCommand class >> shellCommand: aString platform: aPlatform [

	^ (self program: aPlatform subprocessShellProgram) arguments: (aPlatform subprocessShellArgumentsFor: aString)
]

{ #category : 'accessing' }
SPXCommand >> argumentVector [
	"What the program receives: by convention its own name comes first"

	^ { program } , arguments
]

{ #category : 'accessing' }
SPXCommand >> arguments [
	"A copy: changing it does not change me"

	^ arguments copy
]

{ #category : 'modifying' }
SPXCommand >> arguments: aCollectionOfStrings [

	^ self changed: [ :command | command setArguments: aCollectionOfStrings asArray ]
]

{ #category : 'private' }
SPXCommand >> changed: aBlock [

	| changed |
	changed := self copy.
	aBlock value: changed.
	^ changed
]

{ #category : 'modifying' }
SPXCommand >> environmentAt: aName put: aValue [

	^ self changed: [ :command | command setEnvironmentAt: aName put: aValue ]
]

{ #category : 'accessing' }
SPXCommand >> environmentFrom: inheritedVariables [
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
SPXCommand >> hasPipedStderr [
	"Whether stderr reaches the image as a Stream of its own"

	^ stderrWiring isPipe and: [ mergesStderr not ]
]

{ #category : 'initialization' }
SPXCommand >> initialize [

	super initialize.
	arguments := #(  ).
	environmentOverrides := Dictionary new.
	inheritsEnvironment := true.
	stdinWiring := stdoutWiring := stderrWiring := SPXStreamWiring pipe.
	mergesStderr := false.
	showsConsole := false
]

{ #category : 'modifying' }
SPXCommand >> mergeStderr [
	"stderr joins stdout; the stderr wiring no longer matters"

	^ self changed: [ :command | command setMergesStderr ]
]

{ #category : 'testing' }
SPXCommand >> mergesStderr [

	^ mergesStderr
]

{ #category : 'copying' }
SPXCommand >> postCopy [

	environmentOverrides := environmentOverrides copy
]

{ #category : 'printing' }
SPXCommand >> printOn: aStream [

	self argumentVector do: [ :each | aStream << each ] separatedBy: [ aStream space ]
]

{ #category : 'accessing' }
SPXCommand >> program [

	^ program
]

{ #category : 'running' }
SPXCommand >> run [
	"Run me to my end, without input. Answer the Result. Only the active Pharo Process waits."

	^ self runIn: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runChecked [
	"Like #run, but signal SPXNonZeroExit unless I end with exit code 0"

	^ self runCheckedIn: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runCheckedIn: aSpawner [

	| result |
	result := self runIn: aSpawner.
	result isSuccess ifFalse: [ SPXNonZeroExit signalFor: self result: result ].
	^ result
]

{ #category : 'running' }
SPXCommand >> runIn: aSpawner [

	^ (self spawnWithoutInputIn: aSpawner) result
]

{ #category : 'running' }
SPXCommand >> runWithTimeout: aDuration [
	"Like #run, but if I am still running after aDuration, kill me and signal SPXTimeout"

	^ self runWithTimeout: aDuration in: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runWithTimeout: aDuration in: aSpawner [

	| child |
	child := self spawnWithoutInputIn: aSpawner.
	(child waitForExitFor: aDuration) ifNil: [
		child kill.
		SPXTimeout
			signalFor: self
			after: aDuration
			stdout: child stdout nextAvailable
			stderr: child stderr nextAvailable ].
	^ child result
]

{ #category : 'initialization' }
SPXCommand >> setArguments: anArray [
	"A copy of my own: the caller who gave it cannot change me through it"

	arguments := anArray copy
]

{ #category : 'initialization' }
SPXCommand >> setEnvironmentAt: aName put: aValue [

	environmentOverrides at: aName put: aValue
]

{ #category : 'initialization' }
SPXCommand >> setInheritsEnvironment: aBoolean [

	inheritsEnvironment := aBoolean
]

{ #category : 'initialization' }
SPXCommand >> setMergesStderr [

	mergesStderr := true
]

{ #category : 'initialization' }
SPXCommand >> setProgram: aString [

	program := aString
]

{ #category : 'initialization' }
SPXCommand >> setShowsConsole [

	showsConsole := true
]

{ #category : 'initialization' }
SPXCommand >> setStderrWiring: aWiring [

	stderrWiring := aWiring
]

{ #category : 'initialization' }
SPXCommand >> setStdinWiring: aWiring [

	stdinWiring := aWiring
]

{ #category : 'initialization' }
SPXCommand >> setStdoutWiring: aWiring [

	stdoutWiring := aWiring
]

{ #category : 'initialization' }
SPXCommand >> setWorkingDirectory: aPathString [

	workingDirectory := aPathString
]

{ #category : 'modifying' }
SPXCommand >> showConsole [
	"Windows only: let the Child Process open a console window"

	^ self changed: [ :command | command setShowsConsole ]
]

{ #category : 'testing' }
SPXCommand >> showsConsole [

	^ showsConsole
]

{ #category : 'running' }
SPXCommand >> spawn [
	"Start me. Answer the Child Process, which is running in the background."

	^ self spawnIn: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> spawnIn: aSpawner [

	^ aSpawner spawn: self
]

{ #category : 'private' }
SPXCommand >> spawnWithoutInputIn: aSpawner [

	| child |
	child := self spawnIn: aSpawner.
	child stdin close.
	^ child
]

{ #category : 'modifying' }
SPXCommand >> stderr: aWiring [

	^ self changed: [ :command | command setStderrWiring: aWiring ]
]

{ #category : 'accessing' }
SPXCommand >> stderrWiring [

	^ stderrWiring
]

{ #category : 'modifying' }
SPXCommand >> stdin: aWiring [

	^ self changed: [ :command | command setStdinWiring: aWiring ]
]

{ #category : 'accessing' }
SPXCommand >> stdinWiring [

	^ stdinWiring
]

{ #category : 'modifying' }
SPXCommand >> stdout: aWiring [

	^ self changed: [ :command | command setStdoutWiring: aWiring ]
]

{ #category : 'accessing' }
SPXCommand >> stdoutWiring [

	^ stdoutWiring
]

{ #category : 'modifying' }
SPXCommand >> withoutInheritedEnvironment [

	^ self changed: [ :command | command setInheritsEnvironment: false ]
]

{ #category : 'accessing' }
SPXCommand >> workingDirectory [
	"A path string, or nil for the working directory of the image"

	^ workingDirectory
]

{ #category : 'modifying' }
SPXCommand >> workingDirectory: aPathOrFileReference [

	^ self changed: [ :command | command setWorkingDirectory: aPathOrFileReference asFileReference fullName ]
]

{ #category : 'instance creation' }
SPXCommand class >> program: aString arguments: aCollectionOfStrings [

	^ (self program: aString) arguments: aCollectionOfStrings
]

{ #category : 'running' }
SPXCommand class >> run: aProgramAndArguments [
	"Run a program to its end, in one line. Answer its Result.
	aProgramAndArguments is the program followed by its arguments, #('git' 'status'), or the program alone, 'ls'. It is never split into words."

	^ (self commandFor: aProgramAndArguments) run
]

{ #category : 'running' }
SPXCommand class >> runChecked: aProgramAndArguments [
	"Like #run:, but signal SPXNonZeroExit when the program does not exit with 0"

	^ (self commandFor: aProgramAndArguments) runChecked
]

{ #category : 'running' }
SPXCommand class >> spawn: aProgramAndArguments [
	"Start a program, in one line. Answer the Child Process, running in the background. See #run: for aProgramAndArguments."

	^ (self commandFor: aProgramAndArguments) spawn
]

{ #category : 'private' }
SPXCommand class >> commandFor: aProgramAndArguments [

	| all |
	all := aProgramAndArguments isString
		       ifTrue: [ { aProgramAndArguments } ]
		       ifFalse: [ aProgramAndArguments asArray ].
	(all isEmpty or: [ all first isEmpty ]) ifTrue: [ SPXError signal: 'No program given' ].
	^ self program: all first arguments: all allButFirst
]
