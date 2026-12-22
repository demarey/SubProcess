"
I am a Result: the Exit Status of a finished Child Process together with everything it wrote to stdout and stderr, as bytes.

I am an immutable value object.
"
Class {
	#name : 'SPXResult',
	#superclass : 'Object',
	#instVars : [
		'exitStatus',
		'stdout',
		'stderr'
	],
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPXResult class >> exitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes [

	^ self new setExitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes
]

{ #category : 'private' }
SPXResult >> decode: bytes [
	"UTF-8, replacing what is not valid instead of failing"

	^ SPXUtf8Decoder decodeAll: bytes
]

{ #category : 'accessing' }
SPXResult >> exitCode [
	"nil when the Child Process was terminated by a signal"

	^ exitStatus exitCode
]

{ #category : 'accessing' }
SPXResult >> exitStatus [

	^ exitStatus
]

{ #category : 'testing' }
SPXResult >> isSuccess [

	^ exitStatus isSuccess
]

{ #category : 'printing' }
SPXResult >> printOn: aStream [

	aStream << 'Result(' << exitStatus printString << ')'
]

{ #category : 'initialization' }
SPXResult >> setExitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes [

	exitStatus := anExitStatus.
	stdout := stdoutBytes.
	stderr := stderrBytes
]

{ #category : 'accessing' }
SPXResult >> stderr [

	^ stderr
]

{ #category : 'accessing' }
SPXResult >> stderrString [

	^ self decode: stderr
]

{ #category : 'accessing' }
SPXResult >> stdout [

	^ stdout
]

{ #category : 'accessing' }
SPXResult >> stdoutString [

	^ self decode: stdout
]
