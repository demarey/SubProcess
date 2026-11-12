"
I am the stdin of a Child Process, seen from the image.

	child stdin nextPutAll: #[1 2 3].
	child stdin nextPutAllText: 'hello'.
	child stdin close.

Writing suspends the active Pharo Process until the Child Process has accepted everything; the Poller does the actual writing. If the Child Process no longer reads its stdin, the writer gets an SPBrokenPipe.
"
Class {
	#name : 'SPChildInput',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'poller',
		'unsent',
		'sentCount',
		'closeRequested',
		'closed',
		'breakage',
		'monitor'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'servicing' }
SPChildInput >> abandon [
	"My stream identifier is no longer valid: forget it without touching the Shim"

	monitor critical: [
		stream := nil.
		self stopAccepting ]
]

{ #category : 'private' }
SPChildInput >> breakBecause: aReason [
	"Fail the waiting writer and every later one"

	breakage := aReason.
	unsent := #[  ].
	sentCount := 0
]

{ #category : 'writing' }
SPChildInput >> close [
	"End the input of the Child Process, once everything written so far has been accepted. Does not wait."

	monitor critical: [ closeRequested := true ].
	poller wake
]

{ #category : 'testing' }
SPChildInput >> hasUnsent [

	^ sentCount < unsent size
]

{ #category : 'testing' }
SPChildInput >> hasWork [
	"Whether the Poller still has something to do for me"

	^ monitor critical: [ closed not and: [ self hasUnsent or: [ closeRequested ] ] ]
]

{ #category : 'initialization' }
SPChildInput >> initialize [

	super initialize.
	unsent := #[  ].
	sentCount := 0.
	closeRequested := false.
	closed := false
]

{ #category : 'writing' }
SPChildInput >> nextPutAll: bytes [
	"Suspends the active Pharo Process until the Child Process has accepted all bytes"

	monitor critical: [
		self refuseIfUnwritable.
		unsent := (unsent allButFirst: sentCount) , bytes.
		sentCount := 0.
		poller wake.
		monitor waitWhile: [ self hasUnsent ].
		self refuseIfBroken ]
]

{ #category : 'writing' }
SPChildInput >> nextPutAllText: aString [
	"Write aString as UTF-8"

	self nextPutAll: aString utf8Encoded
]

{ #category : 'private' }
SPChildInput >> refuseIfBroken [

	breakage ifNotNil: [ SPBrokenPipe signal: breakage ]
]

{ #category : 'private' }
SPChildInput >> refuseIfUnwritable [

	self refuseIfBroken.
	(closed or: [ closeRequested ]) ifTrue: [ SPBrokenPipe signal: 'stdin is closed' ]
]

{ #category : 'private' }
SPChildInput >> closeNowOn: aProcessBackend [

	stream ifNotNil: [ aProcessBackend closeNow: stream ].
	stream := nil.
	closed := true
]

{ #category : 'private' }
SPChildInput >> closeOn: aProcessBackend [
	"Answer whether I am closed now: the Shim may still be delivering what it accepted, and then wants to be asked again"

	closed := aProcessBackend close: stream.
	closed ifTrue: [ stream := nil ].
	^ closed
]

{ #category : 'servicing' }
SPChildInput >> flushTo: aProcessBackend [
	"Sent by the Poller. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := self hasWork and: [ self sendTo: aProcessBackend ].
		  progressed ifTrue: [ monitor signalAll ].
		  progressed ]
]

{ #category : 'servicing' }
SPChildInput >> releaseFrom: aProcessBackend [
	"Nothing more will be written: close my stream, if it is still open"

	monitor critical: [
		self closeNowOn: aProcessBackend.
		self stopAccepting ]
]

{ #category : 'private' }
SPChildInput >> sendTo: aProcessBackend [
	"Answer whether anything happened"

	| accepted |
	self hasUnsent ifFalse: [ ^ self closeOn: aProcessBackend ].
	accepted := [ aProcessBackend write: unsent startingAt: sentCount + 1 to: stream ]
		            on: SPBrokenPipe
		            do: [ :broken |
			            self breakBecause: broken messageText.
			            self closeNowOn: aProcessBackend.
			            ^ true ].
	sentCount := sentCount + accepted.
	^ accepted > 0
]

{ #category : 'private' }
SPChildInput >> stopAccepting [
	"Fail the waiting writer and every later one"

	self breakBecause: 'The child process is no longer attached'.
	closed := true.
	monitor signalAll
]

{ #category : 'instance creation' }
SPChildInput class >> stream: aStreamIdOrNil poller: aPoller monitor: aMonitor [
	"nil for a stdin that is not piped to the image: nothing can be written to it. aMonitor is the one of my Child Process, which guards everything about it."

	^ self new setStream: aStreamIdOrNil poller: aPoller monitor: aMonitor
]

{ #category : 'initialization' }
SPChildInput >> setStream: aStreamIdOrNil poller: aPoller monitor: aMonitor [

	stream := aStreamIdOrNil.
	poller := aPoller.
	monitor := aMonitor.
	closed := stream isNil
]
