"
I am a Command: what to run — program, arguments, working directory, environment and Stream Wiring. I am built and run on the spot, configured with a cascade:

	(SPXCommand program: 'git')
		arguments: #('status');
		workingDirectory: '/my/repo';
		run

Send #copy to get a variant that can be changed without changing me.

The environment is inherited from the image unless #withoutInheritedEnvironment is sent; #withoutEnvironmentVariable: leaves out single variables of the image, #environmentAt:put: adds or replaces single variables.
"
Class {
	#name : 'SPXCommand',
	#superclass : 'Object',
	#instVars : [
		'program',
		'arguments',
		'workingDirectory',
		'environmentOverrides',
		'removedEnvironmentVariables',
		'inheritsEnvironment',
		'input',
		'stdinWiring',
		'stdoutWiring',
		'stderrWiring',
		'mergesStderr',
		'showsConsole',
		'passesArgumentsVerbatim'
	],
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPXCommand class >> program: aStringOrFileReference [

	^ self new setProgram: aStringOrFileReference
]

{ #category : 'instance creation' }
SPXCommand class >> shellCommand: aString [
	"A command line for the shell of the current platform. Shells differ: such a command is not portable."

	^ self shellCommand: aString platform: OSPlatform current
]

{ #category : 'instance creation' }
SPXCommand class >> shellCommand: aString platform: aPlatform [

	^ aPlatform subprocessShellCommandFor: aString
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

{ #category : 'configuring' }
SPXCommand >> arguments: aCollection [
	"Strings and file references. A copy of my own: the caller who gave them cannot change me through them."

	aCollection isString ifTrue: [
		SPXError signal: 'arguments: takes a collection, such as #(''hello''), not ' , aCollection printString ].
	arguments := aCollection asArray collect: [ :each | self textOf: each ]
]

{ #category : 'configuring' }
SPXCommand >> environmentAt: aName put: aValue [

	environmentOverrides at: aName put: (self textOf: aValue)
]

{ #category : 'accessing' }
SPXCommand >> commandLineHint [
	"What to add to a failure to spawn me when my program looks like a command line, such as 'git status'; empty otherwise"

	| words |
	words := program substrings.
	(words size < 2 or: [ arguments notEmpty or: [ words first includesAny: '/\' ] ]) ifTrue: [ ^ '' ].
	^ '. A string is not split into words: use ' , words asArray printString , ', or runShellCommand: for a shell command line'
]

{ #category : 'accessing' }
SPXCommand >> environmentFrom: inheritedVariables [
	"The complete environment of the Child Process as 'NAME=value' strings, given the variables of the image.
	nil means: exactly the environment of the image."

	| variables |
	(inheritsEnvironment and: [ environmentOverrides isEmpty and: [ removedEnvironmentVariables isEmpty ] ]) ifTrue: [ ^ nil ].
	variables := inheritsEnvironment
		             ifTrue: [ inheritedVariables copy ]
		             ifFalse: [ Dictionary new ].
	removedEnvironmentVariables do: [ :each | variables removeKey: each ifAbsent: [  ] ].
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
	removedEnvironmentVariables := Set new.
	inheritsEnvironment := true.
	stdinWiring := stdoutWiring := stderrWiring := SPXStreamWiring pipe.
	mergesStderr := false.
	showsConsole := false.
	passesArgumentsVerbatim := false
]

{ #category : 'configuring' }
SPXCommand >> mergeStderr [
	"stderr joins stdout; the stderr wiring no longer matters"

	mergesStderr := true
]

{ #category : 'configuring' }
SPXCommand >> input: aStringOrByteArray [
	"All the Child Process gets to read from stdin, which is closed after it. A string is written as UTF-8. It replaces any other source given for stdin.
	A Child Process that does not read all of it is no error."

	aStringOrByteArray isCollection ifFalse: [
		SPXError signal: 'The input is a string or a ByteArray, not ' , aStringOrByteArray printString , '. To read a file, use stdinFrom:' ].
	stdinWiring := SPXStreamWiring pipe.
	input := aStringOrByteArray isString
		         ifTrue: [ aStringOrByteArray utf8Encoded ]
		         ifFalse: [ aStringOrByteArray asByteArray copy ]
]

{ #category : 'private' }
SPXCommand >> killIfInterrupted: aChildProcess during: aBlock [
	"Nobody else knows aChildProcess: once the wait for it is given up, nobody could stop it any more"

	^ aBlock ifCurtailed: [ aChildProcess isAttached ifTrue: [ aChildProcess kill ] ]
]

{ #category : 'testing' }
SPXCommand >> mergesStderr [

	^ mergesStderr
]

{ #category : 'copying' }
SPXCommand >> postCopy [
	"A copy can be configured without changing me"

	environmentOverrides := environmentOverrides copy.
	removedEnvironmentVariables := removedEnvironmentVariables copy
]

{ #category : 'printing' }
SPXCommand >> printOn: aStream [

	self argumentVector do: [ :each | aStream << each ] separatedBy: [ aStream space ]
]

{ #category : 'printing' }
SPXCommand >> printRedirectionsOn: aStream [

	stdinWiring printRedirection: '<' on: aStream.
	stdoutWiring printRedirection: '>' on: aStream.
	mergesStderr
		ifTrue: [ aStream nextPutAll: ' 2>&1' ]
		ifFalse: [ stderrWiring printRedirection: '2>' on: aStream ]
]

{ #category : 'accessing' }
SPXCommand >> program [

	^ program
]

{ #category : 'running' }
SPXCommand >> run [
	"Run me to my end, with no input but the one given with #input:. Answer the Result. Only the active Pharo Process waits; if it is terminated meanwhile, I am killed."

	^ self runIn: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runChecked [
	"Like #run, but signal SPXNonZeroExit unless I end with exit code 0"

	^ self runCheckedIn: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runCheckedIn: aSpawner [

	^ self ensureSuccess: (self runIn: aSpawner)
]

{ #category : 'running' }
SPXCommand >> runCheckedWithTimeout: aDuration [
	"Like #runWithTimeout:, but signal SPXNonZeroExit unless I end with exit code 0"

	^ self runCheckedWithTimeout: aDuration in: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runCheckedWithTimeout: aDuration in: aSpawner [

	^ self ensureSuccess: (self runWithTimeout: aDuration in: aSpawner)
]

{ #category : 'running' }
SPXCommand >> runIn: aSpawner [

	| child |
	child := self spawnWithoutMoreInputIn: aSpawner.
	^ self killIfInterrupted: child during: [ child result ]
]

{ #category : 'running' }
SPXCommand >> runWithTimeout: aDuration [
	"Like #run, but if I have not ended or my output has not ended after aDuration, kill me and signal SPXTimeout.
	My output outlasts me when I leave a background process behind that holds it; that process is not killed."

	^ self runWithTimeout: aDuration in: SPXSpawner default
]

{ #category : 'running' }
SPXCommand >> runWithTimeout: aDuration in: aSpawner [

	| child |
	SPXError refuseNumberAsDuration: aDuration.
	child := self spawnWithoutMoreInputIn: aSpawner.
	^ (self killIfInterrupted: child during: [ child resultWithin: aDuration ]) ifNil: [
		  child kill.
		  SPXTimeout
			  signalFor: self
			  after: aDuration
			  stdout: child stdout nextAvailable
			  stderr: child stderr nextAvailable ]
]

{ #category : 'initialization' }
SPXCommand >> setProgram: aStringOrFileReference [

	program := self textOf: aStringOrFileReference.
	program ifEmpty: [ SPXError signal: 'No program given' ]
]

{ #category : 'configuring' }
SPXCommand >> showConsole [
	"Windows only: let the Child Process open a console window"

	showsConsole := true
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

	| child |
	child := aSpawner spawn: self.
	input ifNotNil: [ child stdin sendAllAndClose: input ].
	^ child
]

{ #category : 'private' }
SPXCommand >> spawnWithoutMoreInputIn: aSpawner [

	| child |
	child := self spawnIn: aSpawner.
	child stdin close.
	^ child
]

{ #category : 'configuring' }
SPXCommand >> stderr: aWiring [

	aWiring isString ifTrue: [ SPXError signal: 'To write stderr to a file, use stderrTo:' ].
	stderrWiring := aWiring
]

{ #category : 'configuring' }
SPXCommand >> stderrTo: aFileReferenceOrPath [
	"stderr replaces the file, or creates it. A relative path is relative to the working directory of the image."

	self stderr: (SPXStreamWiring file: aFileReferenceOrPath)
]

{ #category : 'accessing' }
SPXCommand >> stderrWiring [

	^ stderrWiring
]

{ #category : 'configuring' }
SPXCommand >> stdin: aWiring [

	aWiring isString ifTrue: [ SPXError signal: 'To read stdin from a file, use stdinFrom:, and to give a text, input:' ].
	stdinWiring := aWiring.
	input := nil
]

{ #category : 'configuring' }
SPXCommand >> stdinFrom: aFileReferenceOrPath [
	"stdin is read from the file. A relative path is relative to the working directory of the image."

	self stdin: (SPXStreamWiring file: aFileReferenceOrPath)
]

{ #category : 'accessing' }
SPXCommand >> stdinWiring [

	^ stdinWiring
]

{ #category : 'configuring' }
SPXCommand >> stdout: aWiring [

	aWiring isString ifTrue: [ SPXError signal: 'To write stdout to a file, use stdoutTo:' ].
	stdoutWiring := aWiring
]

{ #category : 'configuring' }
SPXCommand >> stdoutTo: aFileReferenceOrPath [
	"stdout replaces the file, or creates it. A relative path is relative to the working directory of the image.
	Send #mergeStderr too to have stderr in the same file."

	self stdout: (SPXStreamWiring file: aFileReferenceOrPath)
]

{ #category : 'accessing' }
SPXCommand >> stdoutWiring [

	^ stdoutWiring
]

{ #category : 'printing' }
SPXCommand >> summary [
	"My program and the files my Streams are wired to, as a shell would write them: what a failure to spawn me is about"

	^ String streamContents: [ :stream |
		  stream nextPutAll: program.
		  self printRedirectionsOn: stream ]
]

{ #category : 'accessing' }
SPXCommand >> removedEnvironmentVariables [
	"The names of the variables of the image I leave out. A copy: changing it does not change me."

	^ removedEnvironmentVariables copy
]

{ #category : 'private' }
SPXCommand >> ensureSuccess: aResult [

	aResult isSuccess ifFalse: [ SPXNonZeroExit signalFor: self result: aResult ].
	^ aResult
]

{ #category : 'private' }
SPXCommand >> textOf: aStringOrFileReference [
	"What the Child Process receives. The path of a file is absolute: the Child Process may run in another directory than the image."

	(aStringOrFileReference isNil or: [ aStringOrFileReference isNumber ]) ifTrue: [
		SPXError signal: aStringOrFileReference printString , ' is neither a string nor a file reference' ].
	^ aStringOrFileReference isString
		  ifTrue: [ aStringOrFileReference asString ]
		  ifFalse: [ aStringOrFileReference asFileReference fullName ]
]

{ #category : 'configuring' }
SPXCommand >> withoutEnvironmentVariable: aName [
	"The Child Process does not get this variable of the image. #environmentAt:put: still sets it."

	removedEnvironmentVariables add: aName
]

{ #category : 'configuring' }
SPXCommand >> withoutInheritedEnvironment [

	inheritsEnvironment := false
]

{ #category : 'accessing' }
SPXCommand >> workingDirectory [
	"A path string, or nil for the working directory of the image"

	^ workingDirectory
]

{ #category : 'configuring' }
SPXCommand >> workingDirectory: aPathOrFileReference [

	workingDirectory := aPathOrFileReference asFileReference fullName
]

{ #category : 'accessing' }
SPXCommand >> workingDirectoryErrorMessage [

	| directory |
	workingDirectory ifNil: [ ^ nil ].
	directory := workingDirectory asFileReference.
	directory isDirectory ifTrue: [ ^ nil ].
	^ 'the working directory ' , workingDirectory , (directory exists
		   ifTrue: [ ' is not a directory' ]
		   ifFalse: [ ' does not exist' ])
]

{ #category : 'instance creation' }
SPXCommand class >> program: aStringOrFileReference arguments: aCollection [

	^ (self program: aStringOrFileReference) arguments: aCollection
]

{ #category : 'running' }
SPXCommand class >> outputOf: aProgramAndArguments [
	"The text a program writes to stdout, without its last line end. Signal SPXNonZeroExit when the program does not exit with 0. See #run: for aProgramAndArguments."

	^ SPXUtf8Decoder withoutLineEnd: (self runChecked: aProgramAndArguments) stdoutString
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
SPXCommand class >> runShellCommand: aString [
	"Run a command line through the shell of the current platform, /bin/sh or cmd.exe, to its end, in one line. Answer its Result. Shells differ: such a command is not portable."

	^ (self shellCommand: aString) run
]

{ #category : 'running' }
SPXCommand class >> spawn: aProgramAndArguments [
	"Start a program, in one line. Answer the Child Process, running in the background. See #run: for aProgramAndArguments."

	^ (self commandFor: aProgramAndArguments) spawn
]

{ #category : 'private' }
SPXCommand class >> commandFor: aProgramAndArguments [

	| all |
	all := (aProgramAndArguments isString or: [ aProgramAndArguments isCollection not ])
		       ifTrue: [ { aProgramAndArguments } ]
		       ifFalse: [ aProgramAndArguments asArray ].
	all ifEmpty: [ SPXError signal: 'No program given' ].
	^ self program: all first arguments: all allButFirst
]

{ #category : 'configuring' }
SPXCommand >> passArgumentsVerbatim [
	"Windows only: my arguments reach the command line of the Child Process as they are, instead of quoted for the C runtime. For programs that parse it by rules of their own, such as cmd.exe."

	passesArgumentsVerbatim := true
]

{ #category : 'testing' }
SPXCommand >> passesArgumentsVerbatim [

	^ passesArgumentsVerbatim
]
