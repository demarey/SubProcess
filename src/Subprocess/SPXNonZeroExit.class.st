"
I am signalled by SPXCommand>>#runChecked when the Child Process did not end with exit code 0. I carry its Result.
"
Class {
	#name : 'SPXNonZeroExit',
	#superclass : 'SPXError',
	#instVars : [
		'result'
	],
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPXNonZeroExit class >> signalFor: aCommand result: aResult [

	^ self new
		  setResult: aResult;
		  signal: aCommand printString , ': ' , aResult exitStatus printString
]

{ #category : 'accessing' }
SPXNonZeroExit >> result [

	^ result
]

{ #category : 'initialization' }
SPXNonZeroExit >> setResult: aResult [

	result := aResult
]
