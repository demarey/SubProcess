"
I am signalled by SPXCommand>>#runChecked, SPXCommand>>#runCheckedWithTimeout: and SPXCommand class>>#outputOf: when the Child Process did not end with exit code 0. I carry its Result, and my message ends with the last lines it wrote to stderr.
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
		  signal: aCommand printString , ': ' , aResult exitStatus printString , (self endOf: aResult stderrString)
]

{ #category : 'private' }
SPXNonZeroExit class >> endOf: aString [
	"The last lines of aString, each on a line of its own; nothing if it is blank"

	| lines |
	lines := aString trimRight lines.
	^ String streamContents: [ :stream |
		  (lines last: (self shownStderrLines min: lines size)) do: [ :each |
			  stream lf; nextPutAll: each ] ]
]

{ #category : 'accessing' }
SPXNonZeroExit class >> shownStderrLines [
	"How many lines of stderr my message shows: enough to see the reason, without filling the debugger"

	^ 10
]

{ #category : 'accessing' }
SPXNonZeroExit >> result [

	^ result
]

{ #category : 'initialization' }
SPXNonZeroExit >> setResult: aResult [

	result := aResult
]
