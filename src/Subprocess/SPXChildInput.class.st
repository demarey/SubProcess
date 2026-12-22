"
I am the stdin of a Child Process, seen from the image.

	child stdin nextPutAll: #[1 2 3].
	child stdin nextPutAllText: 'hello'.
	child stdin close.

Writing suspends the active Pharo Process until the Child Process has accepted everything; the Poller does the actual writing. If the Child Process no longer reads its stdin, the writer gets an SPXBrokenPipe.
"
Class {
	#name : 'SPXChildInput',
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
SPXChildInput >> abandon [
	"My stream identifier is no longer valid: forget it without touching the Shim"

	monitor critical: [
		stream := nil.
		self stopAccepting ]
]

{ #category : 'private' }
SPXChildInput >> breakBecause: aReason [
	"Fail the waiting writer and every later one"

	breakage := aReason.
	unsent := #[  ].
	sentCount := 0
]

{ #category : 'writing' }
SPXChildInput >> close [
	"End the input of the Child Process, once everything written so far has been accepted. Does not wait."

	monitor critical: [ closeRequested := true ].
	poller wake
]

{ #category : 'testing' }
SPXChildInput >> hasUnsent [

	^ sentCount < unsent size
]

{ #category : 'testing' }
SPXChildInput >> hasWork [
	"Whether the Poller still has something to do for me"

	^ monitor critical: [ closed not and: [ self hasUnsent or: [ closeRequested ] ] ]
]

{ #category : 'initialization' }
SPXChildInput >> initialize [

	super initialize.
	unsent := #[  ].
	sentCount := 0.
	closeRequested := false.
	closed := false
]

{ #category : 'writing' }
SPXChildInput >> nextPutAll: bytes [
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
SPXChildInput >> nextPutAllText: aString [
	"Write aString as UTF-8"

	self nextPutAll: aString utf8Encoded
]

{ #category : 'private' }
SPXChildInput >> refuseIfBroken [

	breakage ifNotNil: [ SPXBrokenPipe signal: breakage ]
]

{ #category : 'private' }
SPXChildInput >> refuseIfUnwritable [

	self refuseIfBroken.
	(closed or: [ closeRequested ]) ifTrue: [ SPXBrokenPipe signal: 'stdin is closed' ]
]

{ #category : 'private' }
SPXChildInput >> closeNowOn: aProcessBackend [

	stream ifNotNil: [ aProcessBackend closeNow: stream ].
	stream := nil.
	closed := true
]

{ #category : 'private' }
SPXChildInput >> closeOn: aProcessBackend [
	"Answer whether I am closed now: the Shim may still be delivering what it accepted, and then wants to be asked again"

	closed := aProcessBackend close: stream.
	closed ifTrue: [ stream := nil ].
	^ closed
]

{ #category : 'servicing' }
SPXChildInput >> flushTo: aProcessBackend [
	"Sent by the Poller. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := self hasWork and: [ self sendTo: aProcessBackend ].
		  progressed ifTrue: [ monitor signalAll ].
		  progressed ]
]

{ #category : 'servicing' }
SPXChildInput >> releaseFrom: aProcessBackend [
	"Nothing more will be written: close my stream, if it is still open"

	monitor critical: [
		self closeNowOn: aProcessBackend.
		self stopAccepting ]
]

{ #category : 'private' }
SPXChildInput >> sendTo: aProcessBackend [
	"Answer whether anything happened"

	| accepted |
	self hasUnsent ifFalse: [ ^ self closeOn: aProcessBackend ].
	accepted := [ aProcessBackend write: unsent startingAt: sentCount + 1 to: stream ]
		            on: SPXBrokenPipe
		            do: [ :broken |
			            self breakBecause: broken messageText.
			            self closeNowOn: aProcessBackend.
			            ^ true ].
	sentCount := sentCount + accepted.
	^ accepted > 0
]

{ #category : 'private' }
SPXChildInput >> stopAccepting [
	"Fail the waiting writer and every later one"

	self breakBecause: 'The child process is no longer attached'.
	closed := true.
	monitor signalAll
]

{ #category : 'instance creation' }
SPXChildInput class >> stream: aStreamIdOrNil poller: aPoller monitor: aMonitor [
	"nil for a stdin that is not piped to the image: nothing can be written to it. aMonitor is the one of my Child Process, which guards everything about it."

	^ self new setStream: aStreamIdOrNil poller: aPoller monitor: aMonitor
]

{ #category : 'writing' }
SPXChildInput >> sendAllAndClose: bytes [
	"Write bytes and close, without waiting. Nobody is told if the Child Process does not read them all, which it may even have ended without."

	monitor critical: [
		closed ifTrue: [ ^ self ].
		unsent := (unsent allButFirst: sentCount) , bytes.
		sentCount := 0.
		closeRequested := true ].
	poller wake
]

{ #category : 'initialization' }
SPXChildInput >> setStream: aStreamIdOrNil poller: aPoller monitor: aMonitor [

	stream := aStreamIdOrNil.
	poller := aPoller.
	monitor := aMonitor.
	closed := stream isNil
]

{ #category : 'servicing' }
SPXChildInput >> giveUpFrom: aProcessBackend [
	"Nothing more will be written, and my stream may be broken: close it if the Shim still can, forget it either way"

	[ self releaseFrom: aProcessBackend ]
		on: Error
		do: [ :error | self abandon ]
]
