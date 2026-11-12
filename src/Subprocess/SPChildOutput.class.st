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
		'streamNumber',
		'sink',
		'ended',
		'monitor',
		'text'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPChildOutput class >> chunksPerService [
	"How many reads one visit of the Poller may make, so that a Child Process that never stops writing cannot keep the Poller to itself"

	^ 16
]

{ #category : 'instance creation' }
SPChildOutput class >> ended [
	"An output that will never deliver anything, because it is not piped to the image"

	^ self new setEnded
]

{ #category : 'instance creation' }
SPChildOutput class >> streamNumber: anInteger [

	^ self new setStreamNumber: anInteger
]

{ #category : 'instance creation' }
SPChildOutput class >> streamNumber: anInteger wiredIf: isPiped [

	^ isPiped
		  ifTrue: [ self streamNumber: anInteger ]
		  ifFalse: [ self ended ]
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

{ #category : 'servicing' }
SPChildOutput >> collectFrom: aHandle of: aShim [
	"Sent by the Poller. Answer whether anything happened."

	| progressed |
	ended ifTrue: [ ^ false ].
	progressed := false.
	self class chunksPerService timesRepeat: [
		| bytes |
		bytes := aShim read: streamNumber of: aHandle.
		bytes ifNil: [ self end. ^ true ].
		bytes ifEmpty: [ ^ progressed ].
		self collect: bytes.
		progressed := true ].
	^ progressed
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
	ended := false.
	monitor := SPMonitor new
]

{ #category : 'testing' }
SPChildOutput >> isEnded [
	"Nothing more will come; what was collected may still be unread"

	^ ended
]

{ #category : 'reading' }
SPChildOutput >> nextAvailable [
	"The bytes collected since the last read; none if there are none. Never waits."

	^ monitor critical: [ sink takeAll ]
]

{ #category : 'initialization' }
SPChildOutput >> setEnded [

	ended := true
]

{ #category : 'initialization' }
SPChildOutput >> setStreamNumber: anInteger [

	streamNumber := anInteger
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
