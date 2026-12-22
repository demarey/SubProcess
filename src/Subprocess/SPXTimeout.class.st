"
I am signalled by SPXCommand>>#runWithTimeout: and SPXCommand>>#runCheckedWithTimeout: when the Child Process or its output had not ended after the given time. The Child Process has been killed if it was still running. I carry what it had written until then.
"
Class {
	#name : 'SPXTimeout',
	#superclass : 'SPXError',
	#instVars : [
		'stdout',
		'stderr'
	],
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPXTimeout class >> signalFor: aCommand after: aDuration stdout: stdoutBytes stderr: stderrBytes [

	^ self new
		  setStdout: stdoutBytes stderr: stderrBytes;
		  signal: aCommand printString , ': not finished after ' , aDuration printString
]

{ #category : 'initialization' }
SPXTimeout >> setStdout: stdoutBytes stderr: stderrBytes [

	stdout := stdoutBytes.
	stderr := stderrBytes
]

{ #category : 'accessing' }
SPXTimeout >> stderr [

	^ stderr
]

{ #category : 'accessing' }
SPXTimeout >> stdout [

	^ stdout
]
