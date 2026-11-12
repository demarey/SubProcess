"
I am where the bytes of an output Stream of a Child Process go once the Poller has collected them. My subclasses are the possible destinations.
"
Class {
	#name : 'SPOutputSink',
	#superclass : 'Object',
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'testing' }
SPOutputSink class >> isAbstract [

	^ self == SPOutputSink
]

{ #category : 'accepting' }
SPOutputSink >> accept: bytes [

	self subclassResponsibility
]

{ #category : 'reading' }
SPOutputSink >> ensureReadable [
	"Signal an error if what I accept cannot be read back"

	self subclassResponsibility
]

{ #category : 'testing' }
SPOutputSink >> hasUnread [

	^ self subclassResponsibility
]

{ #category : 'reading' }
SPOutputSink >> takeAll [
	"Answer and forget the bytes accepted since the last time"

	^ self subclassResponsibility
]
