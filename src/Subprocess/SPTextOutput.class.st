"
I read an output Stream of a Child Process as UTF-8 text. Line ends are left as the Child Process wrote them, except by #nextLine, which answers lines without them.
"
Class {
	#name : 'SPTextOutput',
	#superclass : 'Object',
	#instVars : [
		'output',
		'decoder',
		'decoded'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPTextOutput class >> on: aChildOutput [

	^ self new setOutput: aChildOutput
]

{ #category : 'private' }
SPTextOutput >> decodeAvailable [

	decoded := decoded , (decoder decode: output nextAvailable).
	output atEnd ifTrue: [ decoded := decoded , decoder finish ]
]

{ #category : 'initialization' }
SPTextOutput >> initialize [

	super initialize.
	decoder := SPUtf8Decoder new.
	decoded := ''
]

{ #category : 'reading' }
SPTextOutput >> nextAvailable [
	"The text collected since the last read. Never waits."

	self decodeAvailable.
	^ self takeFirst: decoded size
]

{ #category : 'reading' }
SPTextOutput >> nextLine [
	"The next line without its line end, or nil at the end. Suspends the active Pharo Process until the line is complete."

	[
	self decodeAvailable.
	self takeLine ifNotNil: [ :line | ^ line ].
	output atEnd ] whileFalse: [ output waitForMore ].
	^ decoded ifEmpty: [ nil ] ifNotEmpty: [ self takeFirst: decoded size ]
]

{ #category : 'initialization' }
SPTextOutput >> setOutput: aChildOutput [

	output := aChildOutput
]

{ #category : 'private' }
SPTextOutput >> takeFirst: aNumberOfCharacters [

	| taken |
	taken := decoded first: aNumberOfCharacters.
	decoded := decoded allButFirst: aNumberOfCharacters.
	^ taken
]

{ #category : 'private' }
SPTextOutput >> takeLine [
	"The first complete line, or nil if there is none yet"

	| lineEnd line |
	lineEnd := decoded indexOf: Character lf.
	lineEnd = 0 ifTrue: [ ^ nil ].
	line := self takeFirst: lineEnd.
	^ line allButLast: ((line endsWith: String crlf) ifTrue: [ 2 ] ifFalse: [ 1 ])
]

{ #category : 'reading' }
SPTextOutput >> upToEnd [
	"All remaining text. Suspends the active Pharo Process until the Stream has ended."

	| rest |
	rest := decoder decode: output upToEnd.
	decoded := decoded , rest , decoder finish.
	^ self takeFirst: decoded size
]
