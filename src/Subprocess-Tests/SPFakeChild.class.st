"
I am a scripted Child Process handed out by SPFakeShim. Tests tell me what to write to my output Streams, how much stdin I accept and when I end.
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
		'stdinClosed',
		'postponedCloses',
		'stdinBroken',
		'stopRequests',
		'released'
	],
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'instance creation' }
SPFakeChild class >> command: aCommand environment: anEnvironment [

	^ self new setCommand: aCommand environment: anEnvironment
]

{ #category : 'shim' }
SPFakeChild >> accept: bytes [
	"Answer how many bytes I took; 0 means: not now"

	| accepted |
	(stdinBroken or: [ stdinClosed ]) ifTrue: [ SPBrokenPipe signal: 'Broken pipe' ].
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

{ #category : 'shim' }
SPFakeChild >> closeStdin [
	"Answer whether my stdin is closed now"

	postponedCloses > 0 ifTrue: [
		postponedCloses := postponedCloses - 1.
		^ false ].
	^ stdinClosed := true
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

{ #category : 'shim' }
SPFakeChild >> exitStatus [

	^ exitStatus
]

{ #category : 'testing' }
SPFakeChild >> hasStdinClosed [

	^ stdinClosed
]

{ #category : 'initialization' }
SPFakeChild >> initialize [

	super initialize.
	outputs := Dictionary new.
	outputs at: 1 put: OrderedCollection new; at: 2 put: OrderedCollection new.
	endedOutputs := Set new.
	received := WriteStream on: ByteArray new.
	acceptLimit := SmallInteger maxVal.
	stdinClosed := false.
	postponedCloses := 0.
	stdinBroken := false.
	stopRequests := OrderedCollection new.
	released := false
]

{ #category : 'testing' }
SPFakeChild >> isReleased [

	^ released
]

{ #category : 'shim' }
SPFakeChild >> pid [

	^ 4242
]

{ #category : 'scripting' }
SPFakeChild >> postponeClosingStdin: aNumberOfTimes [
	"As when the Shim is still delivering bytes it accepted"

	postponedCloses := aNumberOfTimes
]

{ #category : 'shim' }
SPFakeChild >> read: aStreamNumber [
	"Bytes; none when there is nothing right now; nil once the Stream has ended"

	| pending |
	pending := outputs at: aStreamNumber.
	pending ifNotEmpty: [ ^ pending removeFirst ].
	^ (endedOutputs includes: aStreamNumber) ifTrue: [ nil ] ifFalse: [ #[  ] ]
]

{ #category : 'shim' }
SPFakeChild >> receiveStopRequest: aSymbolOrSignalNumber [

	stopRequests add: aSymbolOrSignalNumber
]

{ #category : 'accessing' }
SPFakeChild >> received [
	"Everything written to my stdin"

	^ received contents
]

{ #category : 'shim' }
SPFakeChild >> release [

	released := true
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
