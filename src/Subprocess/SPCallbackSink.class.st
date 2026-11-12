"
I hand the bytes of an output Stream to a callback, through the delivery queue of the Child Process. What went to the callback cannot be read as well.
"
Class {
	#name : 'SPCallbackSink',
	#superclass : 'SPOutputSink',
	#instVars : [
		'callback',
		'deliveries'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPCallbackSink class >> callback: aBlock deliveries: aDeliveryQueue [

	^ self new setCallback: aBlock deliveries: aDeliveryQueue
]

{ #category : 'accepting' }
SPCallbackSink >> accept: bytes [

	deliveries schedule: [ callback value: bytes ]
]

{ #category : 'reading' }
SPCallbackSink >> ensureReadable [

	SPError signal: 'This output is delivered to a callback and cannot be read'
]

{ #category : 'testing' }
SPCallbackSink >> hasUnread [

	^ false
]

{ #category : 'initialization' }
SPCallbackSink >> setCallback: aBlock deliveries: aDeliveryQueue [

	callback := aBlock.
	deliveries := aDeliveryQueue
]

{ #category : 'reading' }
SPCallbackSink >> takeAll [

	^ self ensureReadable
]
