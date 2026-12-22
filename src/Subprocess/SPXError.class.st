"
I am the root of everything Subprocess signals.
"
Class {
	#name : 'SPXError',
	#superclass : 'Error',
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPXError class >> refuseNumberAsDuration: aDuration [

	aDuration isNumber ifTrue: [
		self signal: 'A timeout is a duration, such as 5 seconds, not ' , aDuration printString ]
]
