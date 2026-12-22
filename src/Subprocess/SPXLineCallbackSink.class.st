"
I hand an output Stream of a Child Process to a callback line by line, as text without line ends. The start of a line is kept until the rest of it arrives; the last line may have no line end and is handed over when the output ends.

Lines are decoded in the Pharo Process of the callbacks, not in the Poller.
"
Class {
	#name : 'SPXLineCallbackSink',
	#superclass : 'SPXCallbackSink',
	#instVars : [
		'undelivered',
		'decoder'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPXLineCallbackSink class >> callback: aBlock deliveries: aDeliveryQueue [

	^ self callback: aBlock deliveries: aDeliveryQueue decoder: SPXUtf8Decoder new
]

{ #category : 'instance creation' }
SPXLineCallbackSink class >> callback: aBlock deliveries: aDeliveryQueue decoder: aDecoder [

	^ (super callback: aBlock deliveries: aDeliveryQueue) setDecoder: aDecoder
]

{ #category : 'accepting' }
SPXLineCallbackSink >> accept: bytes [

	undelivered accept: bytes.
	[ undelivered takeLine ifNil: [ ^ self ] ifNotNil: [ :line | self deliverLine: line ] ] repeat
]

{ #category : 'private' }
SPXLineCallbackSink >> deliverLine: bytes [

	deliveries schedule: [ callback value: (decoder decodeLine: bytes) ]
]

{ #category : 'accepting' }
SPXLineCallbackSink >> end [

	undelivered hasUnread ifTrue: [ self deliverLine: undelivered takeAll ]
]

{ #category : 'initialization' }
SPXLineCallbackSink >> initialize [

	super initialize.
	undelivered := SPXCollectingSink new
]

{ #category : 'initialization' }
SPXLineCallbackSink >> setDecoder: aDecoder [

	decoder := aDecoder
]
