"
I am what the Shim identifies one Child Process by: a process identifier and one stream identifier per piped Stream. The Shim is stateless, so it is the image that holds these numbers, and me who remembers which of them may still be used.

For stdin I also hold the memory the Shim needs between two writes (on Windows; elsewhere it needs none). It lives outside the Pharo heap, where it never moves, and I free it when stdin is closed.
"
Class {
	#name : 'SPShimHandle',
	#superclass : 'Object',
	#instVars : [
		'process',
		'streams',
		'writeState',
		'exitReported'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'accessing' }
SPShimHandle class >> noStream [
	"SP_NO_STREAM: the identifier of a Stream that is not piped to the image"

	^ -1
]

{ #category : 'instance creation' }
SPShimHandle class >> process: aProcessId streams: threeStreamIds writeState: anExternalAddress [

	^ self new setProcess: aProcessId streams: threeStreamIds writeState: anExternalAddress
]

{ #category : 'streams' }
SPShimHandle >> forgetStream: aStreamNumber [
	"It was closed: its identifier must not be used again"

	streams at: aStreamNumber + 1 put: self class noStream.
	aStreamNumber = 0 ifTrue: [ self freeWriteState ]
]

{ #category : 'private' }
SPShimHandle >> freeWriteState [

	writeState isNull ifFalse: [ writeState free ].
	writeState := ExternalAddress null
]

{ #category : 'streams' }
SPShimHandle >> hasStream: aStreamNumber [

	^ (self streamAt: aStreamNumber) ~= self class noStream
]

{ #category : 'testing' }
SPShimHandle >> isExitReported [
	"Whether the Shim has reported the end of my process. From then on its identifier may belong to another process: it must not be polled or signalled any more."

	^ exitReported
]

{ #category : 'accessing' }
SPShimHandle >> markExitReported [

	exitReported := true
]

{ #category : 'streams' }
SPShimHandle >> openStreamNumbers [

	^ (0 to: 2) select: [ :each | self hasStream: each ]
]

{ #category : 'accessing' }
SPShimHandle >> process [

	^ process
]

{ #category : 'initialization' }
SPShimHandle >> setProcess: aProcessId streams: threeStreamIds writeState: anExternalAddress [

	process := aProcessId.
	streams := threeStreamIds asArray copy.
	writeState := anExternalAddress.
	exitReported := false
]

{ #category : 'streams' }
SPShimHandle >> streamAt: aStreamNumber [
	"0 is stdin, 1 stdout, 2 stderr"

	^ streams at: aStreamNumber + 1
]

{ #category : 'accessing' }
SPShimHandle >> writeState [
	"The null pointer where the Shim needs none"

	^ writeState
]
