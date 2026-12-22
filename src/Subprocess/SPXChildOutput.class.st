"
I am an output Stream of a Child Process — its stdout or stderr — seen from the image. The Poller collects what the Child Process writes into me as soon as it is available; reading takes it out.

	child stdout upToEnd.         ""all bytes, waits for the end""
	child stdout nextAvailable.   ""the bytes collected so far, never waits""
	child stdout text nextLine.   ""the same, as text""

Instead of being read, I can hand what is collected to a callback: see SPXChildProcess>>#onStdout: and SPXChildProcess>>#onStdoutLine:.
"
Class {
	#name : 'SPXChildOutput',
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
SPXChildOutput class >> chunksPerService [
	"How many reads one visit of the Poller may make, so that a Child Process that never stops writing cannot keep the Poller to itself"

	^ 16
]

{ #category : 'testing' }
SPXChildOutput >> atEnd [
	"Nothing is left to read and nothing more will come"

	^ monitor critical: [ ended and: [ self hasUnread not ] ]
]

{ #category : 'private' }
SPXChildOutput >> collect: bytes [

	monitor critical: [
		sink accept: bytes.
		monitor signalAll ]
]

{ #category : 'callbacks' }
SPXChildOutput >> deliverTo: aBlock through: aDeliveryQueue [
	"From now on aBlock receives the bytes that are collected, starting with what was not read yet"

	self handOverTo: (SPXCallbackSink callback: aBlock deliveries: aDeliveryQueue)
]

{ #category : 'callbacks' }
SPXChildOutput >> deliverLinesTo: aBlock through: aDeliveryQueue [
	"From now on aBlock receives the lines that are collected, as text, starting with what was not read yet"

	self handOverTo: (SPXLineCallbackSink callback: aBlock deliveries: aDeliveryQueue)
]

{ #category : 'private' }
SPXChildOutput >> handOverTo: aSink [
	"I may have ended already: aSink must then be told, since nothing else will"

	monitor critical: [
		| unread |
		unread := sink takeAll.
		sink := aSink.
		unread ifNotEmpty: [ sink accept: unread ].
		ended ifTrue: [ sink end ] ]
]

{ #category : 'servicing' }
SPXChildOutput >> end [
	"Nothing more will come"

	monitor critical: [
		ended := true.
		sink end.
		monitor signalAll ]
]

{ #category : 'private' }
SPXChildOutput >> hasUnread [

	^ sink hasUnread
]

{ #category : 'initialization' }
SPXChildOutput >> initialize [

	super initialize.
	sink := SPXCollectingSink new.
	ended := false
]

{ #category : 'testing' }
SPXChildOutput >> isEnded [
	"Nothing more will come; what was collected may still be unread"

	^ monitor critical: [ ended ]
]

{ #category : 'reading' }
SPXChildOutput >> nextAvailable [
	"The bytes collected since the last read; none if there are none. Never waits."

	^ monitor critical: [ sink takeAll ]
]

{ #category : 'reading' }
SPXChildOutput >> text [
	"Me, read as UTF-8 text"

	^ text ifNil: [ text := SPXTextOutput on: self ]
]

{ #category : 'reading' }
SPXChildOutput >> upToEnd [
	"All remaining bytes. Suspends the active Pharo Process until I have ended."

	^ monitor critical: [
		  sink ensureReadable.
		  monitor waitWhile: [ ended not ].
		  sink takeAll ]
]

{ #category : 'reading' }
SPXChildOutput >> upToLineEnd [
	"The bytes of the next line, its line feed included. The last line may have none; no bytes at the end. Suspends the active Pharo Process until the line is complete."

	^ monitor critical: [
		  | line |
		  monitor waitWhile: [ (line := sink takeLine) isNil and: [ ended not ] ].
		  line ifNil: [ sink takeAll ] ]
]

{ #category : 'servicing' }
SPXChildOutput >> abandon [
	"My stream identifier is no longer valid: forget it without touching the Shim"

	monitor critical: [
		stream := nil.
		self end ]
]

{ #category : 'servicing' }
SPXChildOutput >> collectFrom: aProcessBackend [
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
SPXChildOutput >> releaseFrom: aProcessBackend [
	"Nothing more will be read: close my stream, if it is still open"

	monitor critical: [
		stream ifNotNil: [ aProcessBackend closeNow: stream ].
		stream := nil.
		self end ]
]

{ #category : 'instance creation' }
SPXChildOutput class >> stream: aStreamIdOrNil monitor: aMonitor [
	"nil for an output that is not piped to the image: it will never deliver anything. aMonitor is the one of my Child Process, which guards everything about it."

	^ self new setStream: aStreamIdOrNil monitor: aMonitor
]

{ #category : 'initialization' }
SPXChildOutput >> setStream: aStreamIdOrNil monitor: aMonitor [

	stream := aStreamIdOrNil.
	monitor := aMonitor.
	ended := stream isNil
]

{ #category : 'servicing' }
SPXChildOutput >> giveUpFrom: aProcessBackend [
	"Nothing more will be read, and my stream may be broken: close it if the Shim still can, forget it either way"

	[ self releaseFrom: aProcessBackend ]
		on: Error
		do: [ :error | self abandon ]
]
