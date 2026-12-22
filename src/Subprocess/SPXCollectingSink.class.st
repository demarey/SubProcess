"
I keep the bytes of an output Stream until somebody reads them.

Bytes that were taken stay at the start of my buffer until they are half of it: a long output can then be read line by line without moving what is left for every line.
"
Class {
	#name : 'SPXCollectingSink',
	#superclass : 'SPXOutputSink',
	#instVars : [
		'collected',
		'takenCount'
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

	^ collected position > takenCount
]

{ #category : 'initialization' }
SPXCollectingSink >> initialize [

	super initialize.
	collected := WriteStream on: ByteArray new.
	takenCount := 0
]

{ #category : 'reading' }
SPXCollectingSink >> takeAll [

	^ self takeUpTo: collected position
]

{ #category : 'reading' }
SPXCollectingSink >> takeLine [

	| lineEnd |
	lineEnd := collected originalContents indexOf: Character lf asciiValue startingAt: takenCount + 1.
	(lineEnd = 0 or: [ lineEnd > collected position ]) ifTrue: [ ^ nil ].
	^ self takeUpTo: lineEnd
]

{ #category : 'private' }
SPXCollectingSink >> takeUpTo: anIndex [

	| bytes |
	bytes := collected originalContents copyFrom: takenCount + 1 to: anIndex.
	takenCount := anIndex.
	self cleanUpBuffer.
	^ bytes
]

{ #category : 'private' }
SPXCollectingSink >> cleanUpBuffer [
	"Forget the bytes that were taken, once they are at least half of my buffer. This never moves more bytes than were taken, so reading line by line stays fast."

	| unread |
	takenCount * 2 < collected position ifTrue: [ ^ self ].
	unread := collected originalContents copyFrom: takenCount + 1 to: collected position.
	collected reset; nextPutAll: unread.
	takenCount := 0
]
