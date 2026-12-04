"
I stand in for an OSPlatform in the tests of the system requirements: a test tells me what the Shim needs and what the system has.
"
Class {
	#name : 'SPXFakePlatform',
	#superclass : 'Object',
	#instVars : [
		'minimum',
		'found'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'instance creation' }
SPXFakePlatform class >> needing: aSystemVersionOrNil having: anotherSystemVersionOrNil [

	^ self new setMinimum: aSystemVersionOrNil found: anotherSystemVersionOrNil
]

{ #category : 'accessing' }
SPXFakePlatform >> family [

	^ #Plan9
]

{ #category : 'initialization' }
SPXFakePlatform >> setMinimum: aSystemVersionOrNil found: anotherSystemVersionOrNil [

	minimum := aSystemVersionOrNil.
	found := anotherSystemVersionOrNil
]

{ #category : 'subprocess' }
SPXFakePlatform >> subprocessMinimumSystem [

	^ minimum
]

{ #category : 'subprocess' }
SPXFakePlatform >> subprocessSystemVersion [

	^ found
]
