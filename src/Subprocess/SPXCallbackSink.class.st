"
I hand the bytes of an output Stream to a callback, through the delivery queue of the Child Process. What went to the callback cannot be read as well.
"
Class {
	#name : 'SPXCallbackSink',
	#superclass : 'SPXOutputSink',
	#instVars : [
		'callback',
		'deliveries'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPXCallbackSink class >> callback: aBlock deliveries: aDeliveryQueue [

	^ self new setCallback: aBlock deliveries: aDeliveryQueue
]

{ #category : 'accepting' }
SPXCallbackSink >> accept: bytes [

	deliveries schedule: [ callback value: bytes ]
]

{ #category : 'reading' }
SPXCallbackSink >> ensureReadable [

	SPXError signal: 'This output is delivered to a callback and cannot be read'
]

{ #category : 'testing' }
SPXCallbackSink >> hasUnread [

	^ false
]

{ #category : 'initialization' }
SPXCallbackSink >> setCallback: aBlock deliveries: aDeliveryQueue [

	callback := aBlock.
	deliveries := aDeliveryQueue
]

{ #category : 'reading' }
SPXCallbackSink >> takeAll [

	^ self ensureReadable
]

{ #category : 'reading' }
SPXCallbackSink >> takeLine [

	^ self ensureReadable
]
