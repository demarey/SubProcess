"
I am an output Stream of a Child Process — its stdout or stderr — seen from the image. The Poller collects what the Child Process writes into me as soon as it is available; reading takes it out.

	child stdout upToEnd.         ""all bytes, waits for the end""
	child stdout nextAvailable.   ""the bytes collected so far, never waits""
	child stdout text nextLine.   ""the same, as text""

Instead of being read, I can hand what is collected to a callback: see SPChildProcess>>#onStdout:.
"
Class {
	#name : 'SPChildOutput',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'sink',
		'ended',
		'monitor',
		'text'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'accessing' }
SPChildOutput class >> chunksPerService [
	"How many reads one visit of the Poller may make, so that a Child Process that never stops writing cannot keep the Poller to itself"

	^ 16
]

{ #category : 'testing' }
SPChildOutput >> atEnd [
	"Nothing is left to read and nothing more will come"

	^ monitor critical: [ ended and: [ self hasUnread not ] ]
]

{ #category : 'private' }
SPChildOutput >> collect: bytes [

	monitor critical: [
		sink accept: bytes.
		monitor signalAll ]
]

{ #category : 'callbacks' }
SPChildOutput >> deliverTo: aBlock through: aDeliveryQueue [
	"From now on aBlock receives what is collected, starting with what was not read yet"

	monitor critical: [
		| unread |
		unread := sink takeAll.
		sink := SPCallbackSink callback: aBlock deliveries: aDeliveryQueue.
		unread ifNotEmpty: [ sink accept: unread ] ]
]

{ #category : 'servicing' }
SPChildOutput >> end [
	"Nothing more will come"


	monitor critical: [
		ended := true.
		monitor signalAll ]
]

{ #category : 'private' }
SPChildOutput >> hasUnread [

	^ sink hasUnread
]

{ #category : 'initialization' }
SPChildOutput >> initialize [

	super initialize.
	sink := SPCollectingSink new.
	ended := false
]

{ #category : 'testing' }
SPChildOutput >> isEnded [
	"Nothing more will come; what was collected may still be unread"

	^ monitor critical: [ ended ]
]

{ #category : 'reading' }
SPChildOutput >> nextAvailable [
	"The bytes collected since the last read; none if there are none. Never waits."

	^ monitor critical: [ sink takeAll ]
]

{ #category : 'reading' }
SPChildOutput >> text [
	"Me, read as UTF-8 text"

	^ text ifNil: [ text := SPTextOutput on: self ]
]

{ #category : 'reading' }
SPChildOutput >> upToEnd [
	"All remaining bytes. Suspends the active Pharo Process until I have ended."

	^ monitor critical: [
		  sink ensureReadable.
		  monitor waitWhile: [ ended not ].
		  sink takeAll ]
]

{ #category : 'waiting' }
SPChildOutput >> waitForMore [
	"Suspend the active Pharo Process until there is something to read or I have ended"

	monitor critical: [ monitor waitWhile: [ ended not and: [ self hasUnread not ] ] ]
]

{ #category : 'servicing' }
SPChildOutput >> abandon [
	"My stream identifier is no longer valid: forget it without touching the Shim"

	monitor critical: [
		stream := nil.
		self end ]
]

{ #category : 'servicing' }
SPChildOutput >> collectFrom: aProcessBackend [
	"Sent by the Poller. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := false.
		  self class chunksPerService timesRepeat: [
			  | bytes |
			  ended ifTrue: [ ^ progressed ].
			  bytes := aProcessBackend read: stream.
			  bytes ifNil: [ self releaseFrom: aProcessBackend. ^ true ].
			  bytes ifEmpty: [ ^ progressed ].
			  self collect: bytes.
			  progressed := true ].
		  progressed ]
]

{ #category : 'servicing' }
SPChildOutput >> releaseFrom: aProcessBackend [
	"Nothing more will be read: close my stream, if it is still open"

	monitor critical: [
		stream ifNotNil: [ aProcessBackend closeNow: stream ].
		stream := nil.
		self end ]
]

{ #category : 'instance creation' }
SPChildOutput class >> stream: aStreamIdOrNil monitor: aMonitor [
	"nil for an output that is not piped to the image: it will never deliver anything. aMonitor is the one of my Child Process, which guards everything about it."

	^ self new setStream: aStreamIdOrNil monitor: aMonitor
]

{ #category : 'initialization' }
SPChildOutput >> setStream: aStreamIdOrNil monitor: aMonitor [

	stream := aStreamIdOrNil.
	monitor := aMonitor.
	ended := stream isNil
]
