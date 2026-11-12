"
I am a Child Process: an operating-system process spawned from a Command, running or finished.

	child := (SPCommand program: 'sort') spawn.
	child stdin nextPutAllText: 'b
a
'; close.
	child stdout text upToEnd.
	child waitForExit.

Waiting on me suspends only the Pharo Process that waits; the Poller keeps me up to date in the background. One monitor guards everything about me, my Streams included: I create it and share it with them. Instead of reading my output, callbacks can be given with #onStdout:, #onStderr: and #onExit:.

Once I have ended and all my output was collected, the image detaches from me by itself. #release detaches from me while I am still running, without stopping me.
"
Class {
	#name : 'SPChildProcess',
	#superclass : 'Object',
	#instVars : [
		'backend',
		'process',
		'pid',
		'exitStatus',
		'stdin',
		'stdout',
		'stderr',
		'monitor',
		'deliveries',
		'exitCallbacks',
		'finished',
		'failure'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'servicing' }
SPChildProcess >> abandon [
	"My identifiers are no longer valid: forget them without touching the Shim"

	monitor critical: [
		stdin abandon.
		stdout abandon.
		stderr abandon.
		self detach ]
]

{ #category : 'accessing' }
SPChildProcess >> exitStatus [
	"nil while I am running"

	^ exitStatus
]

{ #category : 'private' }
SPChildProcess >> finish [
	"I have ended and everything I wrote was collected: nothing is left to ask of the Shim"

	finished := true.
	self closeStreams.
	backend forget: process.
	self detach.
	exitCallbacks do: [ :each | self scheduleExitCallback: each ]
]

{ #category : 'initialization' }
SPChildProcess >> initialize [

	super initialize.
	monitor := SPMonitor new.
	deliveries := SPDeliveryQueue new.
	exitCallbacks := OrderedCollection new.
	finished := false
]

{ #category : 'testing' }
SPChildProcess >> isAttached [
	"Whether the image can still observe and reach me"

	^ process isNotNil
]

{ #category : 'private' }
SPChildProcess >> isComplete [
	"Whether I have ended and nothing of mine is left to transfer"

	^ self isRunning not and: [ stdin hasWork not and: [ stdout isEnded and: [ stderr isEnded ] ] ]
]

{ #category : 'testing' }
SPChildProcess >> isRunning [
	"As far as the image knows"

	^ exitStatus isNil
]

{ #category : 'stopping' }
SPChildProcess >> kill [
	"Force me to stop. Does nothing if I have ended."

	self stopWith: [ :attached | backend kill: attached ]
]

{ #category : 'servicing' }
SPChildProcess >> needsService [
	"Whether the Poller still has something to do for me"

	^ self isAttached
]

{ #category : 'private' }
SPChildProcess >> observeExit [
	"The Shim reports an exit once: never ask again after it did"

	self isRunning ifFalse: [ ^ false ].
	exitStatus := backend exitStatusOf: process.
	^ exitStatus isNotNil
]

{ #category : 'callbacks' }
SPChildProcess >> onExit: aBlock [
	"Evaluate aBlock with my Exit Status once I have ended and all my output was delivered"

	monitor critical: [
		exitCallbacks add: aBlock.
		finished ifTrue: [ self scheduleExitCallback: aBlock ] ]
]

{ #category : 'callbacks' }
SPChildProcess >> onStderr: aBlock [
	"Evaluate aBlock with the bytes I write to stderr, as they arrive. They can then no longer be read from #stderr."

	stderr deliverTo: aBlock through: deliveries
]

{ #category : 'callbacks' }
SPChildProcess >> onStdout: aBlock [
	"Evaluate aBlock with the bytes I write to stdout, as they arrive. They can then no longer be read from #stdout."

	stdout deliverTo: aBlock through: deliveries
]

{ #category : 'accessing' }
SPChildProcess >> pid [

	^ pid
]

{ #category : 'stopping' }
SPChildProcess >> release [
	"Give me up: the image detaches from me, but I am not stopped"

	monitor critical: [
		self isAttached ifTrue: [
			self closeStreams.
			self giveUpProcess.
			self detach ] ]
]

{ #category : 'accessing' }
SPChildProcess >> result [
	"My Exit Status and everything I wrote. Suspends the active Pharo Process until I have ended."

	| status |
	status := self waitForExit.
	^ SPResult exitStatus: status stdout: stdout upToEnd stderr: stderr upToEnd
]

{ #category : 'private' }
SPChildProcess >> scheduleExitCallback: aBlock [

	deliveries schedule: [ aBlock value: exitStatus ]
]

{ #category : 'servicing' }
SPChildProcess >> service [
	"Sent by the Poller: bring me up to date with the operating system. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := self isAttached and: [ self transfer ].
		  progressed ifTrue: [ monitor signalAll ].
		  (self isAttached and: [ self isComplete ]) ifTrue: [ self finish ].
		  progressed ]
]

{ #category : 'stopping' }
SPChildProcess >> signal: aSignalNumber [
	"Send me an operating-system signal. Not on Windows. Does nothing if I have ended."

	self stopWith: [ :attached | backend signal: aSignalNumber to: attached ]
]

{ #category : 'accessing' }
SPChildProcess >> stderr [
	"What I write to stderr, as an SPChildOutput"

	^ stderr
]

{ #category : 'accessing' }
SPChildProcess >> stdin [
	"What I read from stdin, as an SPChildInput"

	^ stdin
]

{ #category : 'accessing' }
SPChildProcess >> stdout [
	"What I write to stdout, as an SPChildOutput"

	^ stdout
]

{ #category : 'private' }
SPChildProcess >> stopWith: aBlock [
	"Once my exit was reported, my process identifier may belong to another process: it is not used any more"

	monitor critical: [ self isRunning ifTrue: [ aBlock value: self attachedProcess ] ]
]

{ #category : 'stopping' }
SPChildProcess >> terminate [
	"Ask me to stop: graceful on macOS and Linux, forced on Windows. Does nothing if I have ended."

	self stopWith: [ :attached | backend terminate: attached ]
]

{ #category : 'private' }
SPChildProcess >> transfer [
	"Answer whether anything happened"

	| exited flushed collectedStdout collectedStderr |
	exited := self observeExit.
	flushed := stdin flushTo: backend.
	collectedStdout := stdout collectFrom: backend.
	collectedStderr := stderr collectFrom: backend.
	^ exited or: [ flushed or: [ collectedStdout or: [ collectedStderr ] ] ]
]

{ #category : 'waiting' }
SPChildProcess >> waitForExit [
	"Suspend the active Pharo Process until I have ended. Answer my Exit Status."

	monitor critical: [ monitor waitWhile: [ self isRunning and: [ self isAttached ] ] ].
	^ exitStatus ifNil: [ self attachedProcess ]
]

{ #category : 'waiting' }
SPChildProcess >> waitForExitFor: aDuration [
	"Like #waitForExit, but give up after aDuration and answer nil. I keep running."

	monitor critical: [ monitor waitWhile: [ self isRunning and: [ self isAttached ] ] upTo: aDuration ].
	self isRunning ifTrue: [ self attachedProcess ].
	^ exitStatus
]

{ #category : 'private' }
SPChildProcess >> attachedProcess [

	^ process ifNil: [ SPInvalidHandle signal: self detachedDescription ]
]

{ #category : 'private' }
SPChildProcess >> closeStreams [

	stdin releaseFrom: backend.
	stdout releaseFrom: backend.
	stderr releaseFrom: backend
]

{ #category : 'private' }
SPChildProcess >> detach [

	process := nil.
	monitor signalAll
]

{ #category : 'instance creation' }
SPChildProcess class >> identifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller [

	^ self new setIdentifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller
]

{ #category : 'initialization' }
SPChildProcess >> setIdentifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller [

	backend := aProcessBackend.
	process := someChildIdentifiers process.
	pid := backend pidOf: process.
	stdin := SPChildInput stream: someChildIdentifiers stdin poller: aPoller monitor: monitor.
	stdout := SPChildOutput stream: someChildIdentifiers stdout monitor: monitor.
	stderr := SPChildOutput stream: someChildIdentifiers stderr monitor: monitor
]

{ #category : 'servicing' }
SPChildProcess >> abandonBecause: anError [
	"Sent by the Poller: servicing me failed. My identifiers cannot be trusted any more: forget them, and remember why."

	failure := anError messageText.
	self abandon
]

{ #category : 'private' }
SPChildProcess >> detachedDescription [

	^ failure
		  ifNil: [ 'The child process is no longer attached to the image' ]
		  ifNotNil: [ 'The child process was given up after an error: ' , failure ]
]

{ #category : 'private' }
SPChildProcess >> giveUpProcess [
	"The Shim reports an exit once. If mine was reported, nobody may ask for it again; if not, somebody still has to, or I would stay a zombie."

	self isRunning
		ifTrue: [ backend release: process ]
		ifFalse: [ backend forget: process ]
]
