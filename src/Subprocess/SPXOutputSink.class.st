"
I am where the bytes of an output Stream of a Child Process go once the Poller has collected them. My subclasses are the possible destinations.
"
Class {
	#name : 'SPXOutputSink',
	#superclass : 'Object',
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'testing' }
SPXOutputSink class >> isAbstract [

	^ self == SPXOutputSink
]

{ #category : 'accepting' }
SPXOutputSink >> accept: bytes [

	self subclassResponsibility
]

{ #category : 'accepting' }
SPXOutputSink >> end [
	"Nothing more will be accepted. May be sent more than once."
]

{ #category : 'reading' }
SPXOutputSink >> ensureReadable [
	"Signal an error if what I accept cannot be read back"

	self subclassResponsibility
]

{ #category : 'testing' }
SPXOutputSink >> hasUnread [

	^ self subclassResponsibility
]

{ #category : 'reading' }
SPXOutputSink >> takeAll [
	"Answer and forget the bytes accepted since the last time"

	^ self subclassResponsibility
]

{ #category : 'reading' }
SPXOutputSink >> takeLine [
	"Answer and forget the bytes of the first line, its line feed included. Answer nil if there is no complete line."

	^ self subclassResponsibility
]
