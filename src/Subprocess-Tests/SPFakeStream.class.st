"
I am what SPFakeBackend identifies one Stream of an SPFakeChild by.
"
Class {
	#name : 'SPFakeStream',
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
SPFakeStream class >> child: aFakeChild number: aStreamNumber [

	^ self new setChild: aFakeChild number: aStreamNumber
]

{ #category : 'accessing' }
SPFakeStream >> child [

	^ child
]

{ #category : 'accessing' }
SPFakeStream >> number [
	"0 is stdin, 1 stdout, 2 stderr"

	^ number
]

{ #category : 'initialization' }
SPFakeStream >> setChild: aFakeChild number: aStreamNumber [

	child := aFakeChild.
	number := aStreamNumber
]
