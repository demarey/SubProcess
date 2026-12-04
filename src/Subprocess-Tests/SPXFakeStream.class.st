"
I am what SPXFakeBackend identifies one Stream of an SPXFakeChild by.
"
Class {
	#name : 'SPXFakeStream',
	#superclass : 'Object',
	#instVars : [
		'child',
		'number'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'instance creation' }
SPXFakeStream class >> child: aFakeChild number: aStreamNumber [

	^ self new setChild: aFakeChild number: aStreamNumber
]

{ #category : 'accessing' }
SPXFakeStream >> child [

	^ child
]

{ #category : 'accessing' }
SPXFakeStream >> number [
	"0 is stdin, 1 stdout, 2 stderr"

	^ number
]

{ #category : 'initialization' }
SPXFakeStream >> setChild: aFakeChild number: aStreamNumber [

	child := aFakeChild.
	number := aStreamNumber
]
