"
I am a Child Process: an operating-system process spawned from a Command, running or finished.

	child := (SPXCommand program: 'sort') spawn.
	child stdin nextPutAllText: 'b
a
'; close.
	child stdout text upToEnd.
	child waitForExit.

Waiting on me suspends only the Pharo Process that waits; the Poller keeps me up to date in the background. One monitor guards everything about me, my Streams included: I create it and share it with them. Instead of reading my output, callbacks can be given with #onStdoutLine:, #onStderrLine: and #onExit:, or with #onStdout: and #onStderr: for the bytes as they arrive.

Once I have ended and all my output was collected, the image detaches from me by itself. #release detaches from me while I am still running, without stopping me.
"
Class {
	#name : 'SPXChildProcess',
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
		'failure',
		'stopped',
		'result'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'servicing' }
SPXChildProcess >> abandon [
	"My identifiers are no longer valid: forget them without touching the Shim"

	monitor critical: [
		stdin abandon.
		stdout abandon.
		stderr abandon.
		self detach ]
]

{ #category : 'accessing' }
SPXChildProcess >> exitStatus [
	"nil while I am running"

	^ exitStatus
]

{ #category : 'private' }
SPXChildProcess >> finish [
	"I have ended and everything I wrote was collected: nothing is left to ask of the Shim"

	finished := true.
	self closeStreams.
	backend forget: process.
	self detach.
	exitCallbacks do: [ :each | self scheduleExitCallback: each ]
]

{ #category : 'private' }
SPXChildProcess >> hasEndedOutputs [
	"Whether nothing more will come from stdout and stderr"

	^ stdout isEnded and: [ stderr isEnded ]
]

{ #category : 'private' }
SPXChildProcess >> hasPendingResult [
	"Whether I am still running, or something may still come from my outputs. Never the case once the image is detached from me."

	^ self isAttached and: [ self isRunning or: [ self hasEndedOutputs not ] ]
]

{ #category : 'initialization' }
SPXChildProcess >> initialize [

	super initialize.
	monitor := SPXMonitor new.
	deliveries := SPXDeliveryQueue new.
	exitCallbacks := OrderedCollection new.
	finished := false.
	stopped := false
]

{ #category : 'testing' }
SPXChildProcess >> isAttached [
	"Whether the image can still observe and reach me"

	^ process isNotNil
]

{ #category : 'private' }
SPXChildProcess >> isComplete [
	"Whether I have ended and nothing of mine is left to transfer"

	^ self isRunning not and: [ stdin hasWork not and: [ self hasEndedOutputs ] ]
]

{ #category : 'testing' }
SPXChildProcess >> isRunning [
	"As far as the image knows"

	^ exitStatus isNil
]

{ #category : 'stopping' }
SPXChildProcess >> kill [
	"Force me to stop. Does nothing if I have ended."

	self stopWith: [ :attached | backend kill: attached ]
]

{ #category : 'servicing' }
SPXChildProcess >> needsService [
	"Whether the Poller still has something to do for me"

	^ self isAttached
]

{ #category : 'private' }
SPXChildProcess >> observeExit [
	"The Shim reports an exit once: never ask again after it did"

	self isRunning ifFalse: [ ^ false ].
	exitStatus := backend exitStatusOf: process.
	^ exitStatus isNotNil
]

{ #category : 'callbacks' }
SPXChildProcess >> onExit: aBlock [
	"Evaluate aBlock with my Exit Status once I have ended and all my output was delivered"

	monitor critical: [
		exitCallbacks add: aBlock.
		finished ifTrue: [ self scheduleExitCallback: aBlock ] ]
]

{ #category : 'callbacks' }
SPXChildProcess >> onStderr: aBlock [
	"Evaluate aBlock with the bytes I write to stderr, as they arrive. They can then no longer be read from #stderr."

	stderr deliverTo: aBlock through: deliveries
]

{ #category : 'callbacks' }
SPXChildProcess >> onStderrLine: aBlock [
	"Evaluate aBlock with each line I write to stderr, as text without its line end. They can then no longer be read from #stderr."

	stderr deliverLinesTo: aBlock through: deliveries
]

{ #category : 'callbacks' }
SPXChildProcess >> onStdout: aBlock [
	"Evaluate aBlock with the bytes I write to stdout, as they arrive. They can then no longer be read from #stdout."

	stdout deliverTo: aBlock through: deliveries
]

{ #category : 'callbacks' }
SPXChildProcess >> onStdoutLine: aBlock [
	"Evaluate aBlock with each line I write to stdout, as text without its line end. They can then no longer be read from #stdout."

	stdout deliverLinesTo: aBlock through: deliveries
]

{ #category : 'accessing' }
SPXChildProcess >> pid [

	^ pid
]

{ #category : 'stopping' }
SPXChildProcess >> release [
	"Give me up: the image detaches from me, but I am not stopped"

	monitor critical: [
		self isAttached ifTrue: [
			self closeStreams.
			self giveUpProcess.
			self detach ] ]
]

{ #category : 'accessing' }
SPXChildProcess >> result [
	"My Exit Status and everything I wrote that was not read before. Suspends the active Pharo Process until I and my outputs have ended.
	Taking the output empties my Streams, so the Result is kept: whoever asks again gets the same one."

	monitor critical: [ monitor waitWhile: [ self hasPendingResult ] ].
	^ monitor critical: [ result ifNil: [ result := self takeResult ] ]
]

{ #category : 'private' }
SPXChildProcess >> scheduleExitCallback: aBlock [

	deliveries schedule: [ aBlock value: exitStatus ]
]

{ #category : 'servicing' }
SPXChildProcess >> service [
	"Sent by the Poller: bring me up to date with the operating system. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := self isAttached and: [ self transfer ].
		  progressed ifTrue: [ monitor signalAll ].
		  (self isAttached and: [ self isComplete ]) ifTrue: [ self finish ].
		  progressed ]
]

{ #category : 'stopping' }
SPXChildProcess >> signal: aSignalNumber [
	"Send me an operating-system signal. Not on Windows. Does nothing if I have ended."

	self stopWith: [ :attached | backend signal: aSignalNumber to: attached ]
]

{ #category : 'accessing' }
SPXChildProcess >> stderr [
	"What I write to stderr, as an SPXChildOutput"

	^ stderr
]

{ #category : 'accessing' }
SPXChildProcess >> stdin [
	"What I read from stdin, as an SPXChildInput"

	^ stdin
]

{ #category : 'accessing' }
SPXChildProcess >> stdout [
	"What I write to stdout, as an SPXChildOutput"

	^ stdout
]

{ #category : 'private' }
SPXChildProcess >> stopWith: aBlock [
	"Once my exit was reported, my process identifier may belong to another process: it is not used any more"

	monitor critical: [
		self isRunning ifTrue: [
			aBlock value: self attachedProcess.
			stopped := true ] ]
]

{ #category : 'private' }
SPXChildProcess >> takeResult [
	"Only once nothing more will come from my outputs: taking what they hold then never waits"

	^ SPXResult exitStatus: self waitForExit stdout: stdout upToEnd stderr: stderr upToEnd
]

{ #category : 'stopping' }
SPXChildProcess >> terminate [
	"Ask me to stop: graceful on macOS and Linux, forced on Windows. Does nothing if I have ended."

	self stopWith: [ :attached | backend terminate: attached ]
]

{ #category : 'private' }
SPXChildProcess >> transfer [
	"Answer whether anything happened"

	| exited flushed collectedStdout collectedStderr |
	exited := self observeExit.
	flushed := stdin flushTo: backend.
	collectedStdout := stdout collectFrom: backend.
	collectedStderr := stderr collectFrom: backend.
	^ exited or: [ flushed or: [ collectedStdout or: [ collectedStderr ] ] ]
]

{ #category : 'waiting' }
SPXChildProcess >> waitForExit [
	"Suspend the active Pharo Process until I have ended. Answer my Exit Status."

	monitor critical: [ monitor waitWhile: [ self isRunning and: [ self isAttached ] ] ].
	^ exitStatus ifNil: [ self attachedProcess ]
]

{ #category : 'waiting' }
SPXChildProcess >> waitForExitFor: aDuration [
	"Like #waitForExit, but give up after aDuration and answer nil. I keep running."

	monitor critical: [ monitor waitWhile: [ self isRunning and: [ self isAttached ] ] upTo: aDuration ].
	self isRunning ifTrue: [ self attachedProcess ].
	^ exitStatus
]

{ #category : 'waiting' }
SPXChildProcess >> resultWithin: aDuration [
	"Like #result, but give up after aDuration and answer nil. I keep running, and what I wrote can still be read."

	monitor critical: [ monitor waitWhile: [ self hasPendingResult ] upTo: aDuration ].
	^ self hasPendingResult ifFalse: [ self result ]
]

{ #category : 'private' }
SPXChildProcess >> attachedProcess [

	^ process ifNil: [ SPXInvalidHandle signal: self detachedDescription ]
]

{ #category : 'private' }
SPXChildProcess >> closeStreams [

	stdin releaseFrom: backend.
	stdout releaseFrom: backend.
	stderr releaseFrom: backend
]

{ #category : 'private' }
SPXChildProcess >> detach [

	process := nil.
	monitor signalAll
]

{ #category : 'instance creation' }
SPXChildProcess class >> identifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller [

	^ self new setIdentifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller
]

{ #category : 'initialization' }
SPXChildProcess >> setIdentifiers: someChildIdentifiers backend: aProcessBackend poller: aPoller [

	backend := aProcessBackend.
	process := someChildIdentifiers process.
	pid := backend pidOf: process.
	stdin := SPXChildInput stream: someChildIdentifiers stdin poller: aPoller monitor: monitor.
	stdout := SPXChildOutput stream: someChildIdentifiers stdout monitor: monitor.
	stderr := SPXChildOutput stream: someChildIdentifiers stderr monitor: monitor
]

{ #category : 'servicing' }
SPXChildProcess >> abandonBecause: anError [
	"Sent by the Poller: servicing me failed. Remember why, and give back to the Shim what it still takes, so that neither my pipes nor my process are left behind."

	monitor critical: [
		failure := anError messageText.
		stdin giveUpFrom: backend.
		stdout giveUpFrom: backend.
		stderr giveUpFrom: backend.
		self giveUpProcessDespiteErrors.
		self detach ]
]

{ #category : 'private' }
SPXChildProcess >> detachedDescription [

	^ failure
		  ifNil: [ 'The child process is no longer attached to the image' ]
		  ifNotNil: [ 'The child process was given up after an error: ' , failure ]
]

{ #category : 'private' }
SPXChildProcess >> giveUpProcess [
	"The Shim reports an exit once. If mine was reported, nobody may ask for it again; if not, somebody still has to, or I would stay a zombie."

	self isRunning
		ifTrue: [ backend release: process ]
		ifFalse: [ backend forget: process ]
]

{ #category : 'testing' }
SPXChildProcess >> wasStopped [
	"Whether the image asked me to stop, with #terminate, #kill or #signal:, while I was running. It tells a stop from an exit of my own, which my Exit Status cannot: on Windows a stopped child exits with code 1, and on macOS and Linux a signal may come from anywhere. It says that the image asked, not that this ended me: I may have exited by myself just after."

	^ stopped
]

{ #category : 'private' }
SPXChildProcess >> giveUpProcessDespiteErrors [
	"After an error the Shim may refuse my identifier too: nothing more can be done for me then"

	[ self giveUpProcess ]
		on: Error
		do: [ :error | error return: nil ]
]
