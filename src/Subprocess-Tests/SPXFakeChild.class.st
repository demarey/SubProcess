"
I am a scripted Child Process handed out by SPXFakeBackend. Tests tell me what to write to my output Streams, how much stdin I accept and when I end.

I signal an error when I am used in a way the real Shim forbids: asked for my exit after I reported it, signalled or forgotten at the wrong time, or when one of my Streams is used after it was closed.
"
Class {
	#name : 'SPXFakeChild',
	#superclass : 'Object',
	#instVars : [
		'command',
		'environment',
		'exitStatus',
		'outputs',
		'endedOutputs',
		'received',
		'acceptLimit',
		'closedStreams',
		'exitReported',
		'readFailure',
		'exitPollCount',
		'forgotten',
		'postponedCloses',
		'stdinBroken',
		'stopRequests',
		'released',
		'closeFailure'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'instance creation' }
SPXFakeChild class >> command: aCommand environment: anEnvironment [

	^ self new setCommand: aCommand environment: anEnvironment
]

{ #category : 'process backend' }
SPXFakeChild >> accept: bytes [
	"Answer how many bytes I took; 0 means: not now"

	| accepted |
	self ensureOpen: 0.
	stdinBroken ifTrue: [ SPXBrokenPipe signal: 'Broken pipe' ].
	accepted := bytes first: (acceptLimit min: bytes size).
	received nextPutAll: accepted.
	^ accepted size
]

{ #category : 'scripting' }
SPXFakeChild >> acceptAtMost: aNumberOfBytes [
	"per write"

	acceptLimit := aNumberOfBytes
]

{ #category : 'scripting' }
SPXFakeChild >> breakStdin [

	stdinBroken := true
]

{ #category : 'accessing' }
SPXFakeChild >> command [

	^ command
]

{ #category : 'scripting' }
SPXFakeChild >> endOutputs [

	endedOutputs := #( 1 2 ) asSet
]

{ #category : 'scripting' }
SPXFakeChild >> endWith: anExitStatus [
	"End like a real process does: its output Streams end too"

	exitStatus := anExitStatus.
	self endOutputs
]

{ #category : 'accessing' }
SPXFakeChild >> environment [

	^ environment
]

{ #category : 'scripting' }
SPXFakeChild >> exitWith: anExitCode [

	self endWith: (SPXExitStatus exitCode: anExitCode)
]

{ #category : 'testing' }
SPXFakeChild >> hasStdinClosed [

	^ closedStreams includes: 0
]

{ #category : 'initialization' }
SPXFakeChild >> initialize [

	super initialize.
	outputs := Dictionary new.
	outputs at: 1 put: OrderedCollection new; at: 2 put: OrderedCollection new.
	endedOutputs := Set new.
	received := WriteStream on: ByteArray new.
	acceptLimit := SmallInteger maxVal.
	closedStreams := Set new.
	exitReported := false.
	exitPollCount := 0.
	forgotten := false.
	postponedCloses := 0.
	stdinBroken := false.
	stopRequests := OrderedCollection new.
	released := false
]

{ #category : 'testing' }
SPXFakeChild >> isReleased [
	"Whether the image has given me up, one way or the other"

	^ released or: [ forgotten ]
]

{ #category : 'process backend' }
SPXFakeChild >> pid [

	^ 4242
]

{ #category : 'scripting' }
SPXFakeChild >> postponeClosingStdin: aNumberOfTimes [
	"As when the Shim is still delivering bytes it accepted"

	postponedCloses := aNumberOfTimes
]

{ #category : 'process backend' }
SPXFakeChild >> read: aStreamNumber [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	| pending |
	self ensureOpen: aStreamNumber.
	readFailure ifNotNil: [ SPXError signal: readFailure ].
	pending := outputs at: aStreamNumber.
	pending ifNotEmpty: [ ^ pending removeFirst ].
	^ (endedOutputs includes: aStreamNumber) ifTrue: [ nil ] ifFalse: [ #[  ] ]
]

{ #category : 'process backend' }
SPXFakeChild >> receiveStopRequest: aSymbolOrSignalNumber [

	exitReported ifTrue: [ self error: 'A process was signalled after its exit was reported' ].
	stopRequests add: aSymbolOrSignalNumber
]

{ #category : 'accessing' }
SPXFakeChild >> received [
	"Everything written to my stdin"

	^ received contents
]

{ #category : 'initialization' }
SPXFakeChild >> setCommand: aCommand environment: anEnvironment [

	command := aCommand.
	environment := anEnvironment
]

{ #category : 'accessing' }
SPXFakeChild >> stopRequests [

	^ stopRequests asArray
]

{ #category : 'scripting' }
SPXFakeChild >> writeStderr: bytes [

	(outputs at: 2) add: bytes asByteArray
]

{ #category : 'scripting' }
SPXFakeChild >> writeStdout: bytes [

	(outputs at: 1) add: bytes asByteArray
]

{ #category : 'scripting' }
SPXFakeChild >> endWithoutEndingOutputs: anExitStatus [
	"As when a grandchild still holds my output Streams"

	exitStatus := anExitStatus
]

{ #category : 'process backend' }
SPXFakeChild >> beForgotten [

	exitReported ifFalse: [ self error: 'A process was forgotten before its exit was reported: it would stay a zombie' ].
	forgotten := true
]

{ #category : 'process backend' }
SPXFakeChild >> beReleased [

	exitReported ifTrue: [ self error: 'A process whose exit was reported must be forgotten, not released' ].
	released := true
]

{ #category : 'process backend' }
SPXFakeChild >> close: aStreamNumber [
	"Answer whether the Stream is closed now"

	self ensureOpen: aStreamNumber.
	(aStreamNumber = 0 and: [ postponedCloses > 0 ]) ifTrue: [
		postponedCloses := postponedCloses - 1.
		^ false ].
	closedStreams add: aStreamNumber.
	^ true
]

{ #category : 'process backend' }
SPXFakeChild >> closeNow: aStreamNumber [

	self ensureOpen: aStreamNumber.
	closeFailure ifNotNil: [ SPXError signal: closeFailure ].
	closedStreams add: aStreamNumber
]

{ #category : 'private' }
SPXFakeChild >> ensureOpen: aStreamNumber [

	(closedStreams includes: aStreamNumber) ifTrue: [
		self error: 'Stream ' , aStreamNumber printString , ' was used after it was closed' ]
]

{ #category : 'testing' }
SPXFakeChild >> hasStderrClosed [

	^ closedStreams includes: 2
]

{ #category : 'testing' }
SPXFakeChild >> hasStdoutClosed [

	^ closedStreams includes: 1
]

{ #category : 'process backend' }
SPXFakeChild >> identifiers [
	"What a spawn answers: an identifier for me and for each of my Streams that is piped"

	^ SPXChildIdentifiers
		  process: self
		  stdin: (self streamIf: command stdinWiring isPipe number: 0)
		  stdout: (self streamIf: command stdoutWiring isPipe number: 1)
		  stderr: (self streamIf: command hasPipedStderr number: 2)
]

{ #category : 'testing' }
SPXFakeChild >> isForgotten [
	"Whether my identifier was given back after my exit was reported"

	^ forgotten
]

{ #category : 'process backend' }
SPXFakeChild >> reportExit [
	"My Exit Status, or nil while I run. Like the operating system, I report it once."

	exitReported ifTrue: [ self error: 'A process was asked for its exit after it was reported' ].
	exitPollCount := exitPollCount + 1.
	exitReported := exitStatus isNotNil.
	^ exitStatus
]

{ #category : 'private' }
SPXFakeChild >> streamIf: isPiped number: aStreamNumber [

	^ isPiped ifTrue: [ SPXFakeStream child: self number: aStreamNumber ]
]

{ #category : 'accessing' }
SPXFakeChild >> exitPollCount [
	"How many times I was asked whether I have ended: at least once per service"

	^ exitPollCount
]

{ #category : 'scripting' }
SPXFakeChild >> failReadingWith: aMessage [
	"As when the operating system refuses a read"

	readFailure := aMessage
]

{ #category : 'scripting' }
SPXFakeChild >> failClosingWith: aMessage [
	"As when the operating system refuses a close"

	closeFailure := aMessage
]
