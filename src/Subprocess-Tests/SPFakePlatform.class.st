"
I stand in for an OSPlatform in the tests of the system requirements: a test tells me what the Shim needs and what the system has.
"
Class {
	#name : 'SPFakePlatform',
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
SPFakePlatform class >> needing: aSystemVersionOrNil having: anotherSystemVersionOrNil [

	^ self new setMinimum: aSystemVersionOrNil found: anotherSystemVersionOrNil
]

{ #category : 'accessing' }
SPFakePlatform >> family [

	^ #Plan9
]

{ #category : 'initialization' }
SPFakePlatform >> setMinimum: aSystemVersionOrNil found: anotherSystemVersionOrNil [

	minimum := aSystemVersionOrNil.
	found := anotherSystemVersionOrNil
]

{ #category : 'subprocess' }
SPFakePlatform >> subprocessMinimumSystem [

	^ minimum
]

{ #category : 'subprocess' }
SPFakePlatform >> subprocessSystemVersion [

	^ found
]
