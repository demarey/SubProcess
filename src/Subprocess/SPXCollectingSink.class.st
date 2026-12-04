"
I keep the bytes of an output Stream until somebody reads them.
"
Class {
	#name : 'SPXCollectingSink',
	#superclass : 'SPXOutputSink',
	#instVars : [
		'collected'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'accepting' }
SPXCollectingSink >> accept: bytes [

	collected nextPutAll: bytes
]

{ #category : 'reading' }
SPXCollectingSink >> ensureReadable [
	"always"
]

{ #category : 'testing' }
SPXCollectingSink >> hasUnread [

	^ collected position > 0
]

{ #category : 'initialization' }
SPXCollectingSink >> initialize [

	super initialize.
	collected := WriteStream on: ByteArray new
]

{ #category : 'reading' }
SPXCollectingSink >> takeAll [

	| bytes |
	bytes := collected contents.
	collected reset.
	^ bytes
]
