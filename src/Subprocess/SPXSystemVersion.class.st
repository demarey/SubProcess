"
I am a version of what the Shim depends on in the operating system: macOS itself, the C library of Linux, Windows itself.

	(SPXSystemVersion named: 'glibc' version: '2.27') < (SPXSystemVersion named: 'glibc' version: '2.29')

I compare number by number, so that 2.9 is older than 2.29, and I print as 'glibc 2.27'.
"
Class {
	#name : 'SPXSystemVersion',
	#superclass : 'Object',
	#instVars : [
		'name',
		'version'
	],
	#category : 'Subprocess-Backend',
	#package : 'Subprocess',
	#tag : 'Backend'
}

{ #category : 'instance creation' }
SPXSystemVersion class >> named: aName version: aString [
	"aString is made of numbers separated by dots, as in '10.15.7'"

	^ self new setName: aName version: aString
]

{ #category : 'comparing' }
SPXSystemVersion >> < aSystemVersion [

	| mine theirs |
	mine := self numbers.
	theirs := aSystemVersion numbers.
	1 to: (mine size max: theirs size) do: [ :index |
		| myNumber theirNumber |
		myNumber := mine at: index ifAbsent: [ 0 ].
		theirNumber := theirs at: index ifAbsent: [ 0 ].
		myNumber = theirNumber ifFalse: [ ^ myNumber < theirNumber ] ].
	^ false
]

{ #category : 'private' }
SPXSystemVersion >> numbers [

	^ (version substrings: '.') collect: [ :each | (each select: [ :character | character isDigit ]) asInteger ifNil: [ 0 ] ]
]

{ #category : 'printing' }
SPXSystemVersion >> printOn: aStream [

	aStream << name << ' ' << version
]

{ #category : 'initialization' }
SPXSystemVersion >> setName: aName version: aString [

	name := aName.
	version := aString
]
