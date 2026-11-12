"
I am a scripted Child Process handed out by SPFakeBackend. Tests tell me what to write to my output Streams, how much stdin I accept and when I end.

I signal an error when I am used in a way the real Shim forbids: asked for my exit after I reported it, signalled or forgotten at the wrong time, or when one of my Streams is used after it was closed.
"
Class {
	#name : 'SPFakeChild',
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
		'released'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'instance creation' }
SPFakeChild class >> command: aCommand environment: anEnvironment [

	^ self new setCommand: aCommand environment: anEnvironment
]

{ #category : 'process backend' }
SPFakeChild >> accept: bytes [
	"Answer how many bytes I took; 0 means: not now"

	| accepted |
	self ensureOpen: 0.
	stdinBroken ifTrue: [ SPBrokenPipe signal: 'Broken pipe' ].
	accepted := bytes first: (acceptLimit min: bytes size).
	received nextPutAll: accepted.
	^ accepted size
]

{ #category : 'scripting' }
SPFakeChild >> acceptAtMost: aNumberOfBytes [
	"per write"

	acceptLimit := aNumberOfBytes
]

{ #category : 'scripting' }
SPFakeChild >> breakStdin [

	stdinBroken := true
]

{ #category : 'accessing' }
SPFakeChild >> command [

	^ command
]

{ #category : 'scripting' }
SPFakeChild >> endOutputs [

	endedOutputs := #( 1 2 ) asSet
]

{ #category : 'scripting' }
SPFakeChild >> endWith: anExitStatus [
	"End like a real process does: its output Streams end too"

	exitStatus := anExitStatus.
	self endOutputs
]

{ #category : 'accessing' }
SPFakeChild >> environment [

	^ environment
]

{ #category : 'scripting' }
SPFakeChild >> exitWith: anExitCode [

	self endWith: (SPExitStatus exitCode: anExitCode)
]

{ #category : 'testing' }
SPFakeChild >> hasStdinClosed [

	^ closedStreams includes: 0
]

{ #category : 'initialization' }
SPFakeChild >> initialize [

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
SPFakeChild >> isReleased [
	"Whether the image has given me up, one way or the other"

	^ released or: [ forgotten ]
]

{ #category : 'process backend' }
SPFakeChild >> pid [

	^ 4242
]

{ #category : 'scripting' }
SPFakeChild >> postponeClosingStdin: aNumberOfTimes [
	"As when the Shim is still delivering bytes it accepted"

	postponedCloses := aNumberOfTimes
]

{ #category : 'process backend' }
SPFakeChild >> read: aStreamNumber [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	| pending |
	self ensureOpen: aStreamNumber.
	readFailure ifNotNil: [ SPError signal: readFailure ].
	pending := outputs at: aStreamNumber.
	pending ifNotEmpty: [ ^ pending removeFirst ].
	^ (endedOutputs includes: aStreamNumber) ifTrue: [ nil ] ifFalse: [ #[  ] ]
]

{ #category : 'process backend' }
SPFakeChild >> receiveStopRequest: aSymbolOrSignalNumber [

	exitReported ifTrue: [ self error: 'A process was signalled after its exit was reported' ].
	stopRequests add: aSymbolOrSignalNumber
]

{ #category : 'accessing' }
SPFakeChild >> received [
	"Everything written to my stdin"

	^ received contents
]

{ #category : 'initialization' }
SPFakeChild >> setCommand: aCommand environment: anEnvironment [

	command := aCommand.
	environment := anEnvironment
]

{ #category : 'accessing' }
SPFakeChild >> stopRequests [

	^ stopRequests asArray
]

{ #category : 'scripting' }
SPFakeChild >> writeStderr: bytes [

	(outputs at: 2) add: bytes asByteArray
]

{ #category : 'scripting' }
SPFakeChild >> writeStdout: bytes [

	(outputs at: 1) add: bytes asByteArray
]

{ #category : 'scripting' }
SPFakeChild >> endWithoutEndingOutputs: anExitStatus [
	"As when a grandchild still holds my output Streams"

	exitStatus := anExitStatus
]

{ #category : 'process backend' }
SPFakeChild >> beForgotten [

	exitReported ifFalse: [ self error: 'A process was forgotten before its exit was reported: it would stay a zombie' ].
	forgotten := true
]

{ #category : 'process backend' }
SPFakeChild >> beReleased [

	exitReported ifTrue: [ self error: 'A process whose exit was reported must be forgotten, not released' ].
	released := true
]

{ #category : 'process backend' }
SPFakeChild >> close: aStreamNumber [
	"Answer whether the Stream is closed now"

	self ensureOpen: aStreamNumber.
	(aStreamNumber = 0 and: [ postponedCloses > 0 ]) ifTrue: [
		postponedCloses := postponedCloses - 1.
		^ false ].
	closedStreams add: aStreamNumber.
	^ true
]

{ #category : 'process backend' }
SPFakeChild >> closeNow: aStreamNumber [

	self ensureOpen: aStreamNumber.
	closedStreams add: aStreamNumber
]

{ #category : 'private' }
SPFakeChild >> ensureOpen: aStreamNumber [

	(closedStreams includes: aStreamNumber) ifTrue: [
		self error: 'Stream ' , aStreamNumber printString , ' was used after it was closed' ]
]

{ #category : 'testing' }
SPFakeChild >> hasStderrClosed [

	^ closedStreams includes: 2
]

{ #category : 'testing' }
SPFakeChild >> hasStdoutClosed [

	^ closedStreams includes: 1
]

{ #category : 'process backend' }
SPFakeChild >> identifiers [
	"What a spawn answers: an identifier for me and for each of my Streams that is piped"

	^ SPChildIdentifiers
		  process: self
		  stdin: (self streamIf: command stdinWiring isPipe number: 0)
		  stdout: (self streamIf: command stdoutWiring isPipe number: 1)
		  stderr: (self streamIf: command hasPipedStderr number: 2)
]

{ #category : 'testing' }
SPFakeChild >> isForgotten [
	"Whether my identifier was given back after my exit was reported"

	^ forgotten
]

{ #category : 'process backend' }
SPFakeChild >> reportExit [
	"My Exit Status, or nil while I run. Like the operating system, I report it once."

	exitReported ifTrue: [ self error: 'A process was asked for its exit after it was reported' ].
	exitPollCount := exitPollCount + 1.
	exitReported := exitStatus isNotNil.
	^ exitStatus
]

{ #category : 'private' }
SPFakeChild >> streamIf: isPiped number: aStreamNumber [

	^ isPiped ifTrue: [ SPFakeStream child: self number: aStreamNumber ]
]

{ #category : 'accessing' }
SPFakeChild >> exitPollCount [
	"How many times I was asked whether I have ended: at least once per service"

	^ exitPollCount
]

{ #category : 'scripting' }
SPFakeChild >> failReadingWith: aMessage [
	"As when the operating system refuses a read"

	readFailure := aMessage
]
