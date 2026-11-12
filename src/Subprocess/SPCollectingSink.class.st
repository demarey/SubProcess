"
I keep the bytes of an output Stream until somebody reads them.
"
Class {
	#name : 'SPCollectingSink',
	#superclass : 'SPOutputSink',
	#instVars : [
		'collected'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accepting' }
SPCollectingSink >> accept: bytes [

	collected nextPutAll: bytes
]

{ #category : 'reading' }
SPCollectingSink >> ensureReadable [
	"always"
]

{ #category : 'testing' }
SPCollectingSink >> hasUnread [

	^ collected position > 0
]

{ #category : 'initialization' }
SPCollectingSink >> initialize [

	super initialize.
	collected := WriteStream on: ByteArray new
]

{ #category : 'reading' }
SPCollectingSink >> takeAll [

	| bytes |
	bytes := collected contents.
	collected reset.
	^ bytes
]
