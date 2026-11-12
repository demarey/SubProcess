"
I am signalled by SPCommand>>#runChecked when the Child Process did not end with exit code 0. I carry its Result.
"
Class {
	#name : 'SPNonZeroExit',
	#superclass : 'SPError',
	#instVars : [
		'result'
	],
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPNonZeroExit class >> signalFor: aCommand result: aResult [

	^ self new
		  setResult: aResult;
		  signal: aCommand printString , ': ' , aResult exitStatus printString
]

{ #category : 'accessing' }
SPNonZeroExit >> result [

	^ result
]

{ #category : 'initialization' }
SPNonZeroExit >> setResult: aResult [

	result := aResult
]
