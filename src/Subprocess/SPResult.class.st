"
I am a Result: the Exit Status of a finished Child Process together with everything it wrote to stdout and stderr, as bytes.

I am an immutable value object.
"
Class {
	#name : 'SPResult',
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
SPResult class >> exitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes [

	^ self new setExitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes
]

{ #category : 'private' }
SPResult >> decode: bytes [
	"UTF-8, replacing what is not valid instead of failing"

	^ SPUtf8Decoder decodeAll: bytes
]

{ #category : 'accessing' }
SPResult >> exitStatus [

	^ exitStatus
]

{ #category : 'testing' }
SPResult >> isSuccess [

	^ exitStatus isSuccess
]

{ #category : 'printing' }
SPResult >> printOn: aStream [

	aStream << 'Result(' << exitStatus printString << ')'
]

{ #category : 'initialization' }
SPResult >> setExitStatus: anExitStatus stdout: stdoutBytes stderr: stderrBytes [

	exitStatus := anExitStatus.
	stdout := stdoutBytes.
	stderr := stderrBytes
]

{ #category : 'accessing' }
SPResult >> stderr [

	^ stderr
]

{ #category : 'accessing' }
SPResult >> stderrString [

	^ self decode: stderr
]

{ #category : 'accessing' }
SPResult >> stdout [

	^ stdout
]

{ #category : 'accessing' }
SPResult >> stdoutString [

	^ self decode: stdout
]
