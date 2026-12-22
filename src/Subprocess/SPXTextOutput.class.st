"
I read an output Stream of a Child Process as UTF-8 text. Line ends are left as the Child Process wrote them, except by #nextLine, which answers lines without them.

I take from the output only what I answer: what was not read as text yet can still be read as bytes, or found in the Result.
"
Class {
	#name : 'SPXTextOutput',
	#superclass : 'Object',
	#instVars : [
		'output',
		'decoder'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPXTextOutput class >> on: aChildOutput [

	^ self new setOutput: aChildOutput
]

{ #category : 'private' }
SPXTextOutput >> decode: bytes [
	"Once the output has ended, a character that is still cut will never be completed"

	| decoded |
	decoded := decoder decode: bytes.
	^ output atEnd
		  ifTrue: [ decoded , decoder finish ]
		  ifFalse: [ decoded ]
]

{ #category : 'initialization' }
SPXTextOutput >> initialize [

	super initialize.
	decoder := SPXUtf8Decoder new
]

{ #category : 'reading' }
SPXTextOutput >> nextAvailable [
	"The text collected since the last read. Never waits."

	^ self decode: output nextAvailable
]

{ #category : 'reading' }
SPXTextOutput >> nextLine [
	"The next line without its line end, or nil at the end. Suspends the active Pharo Process until the line is complete."

	^ (self decode: output upToLineEnd)
		  ifEmpty: [ nil ]
		  ifNotEmpty: [ :line | self withoutLineEnd: line ]
]

{ #category : 'initialization' }
SPXTextOutput >> setOutput: aChildOutput [

	output := aChildOutput
]

{ #category : 'reading' }
SPXTextOutput >> upToEnd [
	"All remaining text. Suspends the active Pharo Process until the Stream has ended."

	^ self decode: output upToEnd
]

{ #category : 'private' }
SPXTextOutput >> withoutLineEnd: aLine [

	(aLine endsWith: String crlf) ifTrue: [ ^ aLine allButLast: 2 ].
	(aLine endsWith: String lf) ifTrue: [ ^ aLine allButLast ].
	^ aLine
]
