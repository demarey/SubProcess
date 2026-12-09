"
I am the Stream Wiring where the Stream is connected to a file: the Child Process reads its stdin from it, or writes its stdout or stderr to it. An output file is replaced, or created if it is missing.

I hold the absolute path of the file, so a relative one is relative to the working directory of the image, never to the one of the Command.
"
Class {
	#name : 'SPXFileWiring',
	#superclass : 'SPXStreamWiring',
	#instVars : [
		'path'
	],
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPXFileWiring class >> file: aFileReferenceOrPath [

	^ self new setPath: aFileReferenceOrPath asFileReference fullName
]

{ #category : 'comparing' }
SPXFileWiring >> = anObject [

	^ super = anObject and: [ path = anObject shimPath ]
]

{ #category : 'comparing' }
SPXFileWiring >> hash [

	^ path hash
]

{ #category : 'printing' }
SPXFileWiring >> printRedirection: anOperator on: aStream [

	aStream space; nextPutAll: anOperator; space; nextPutAll: path
]

{ #category : 'initialization' }
SPXFileWiring >> setPath: aString [

	path := aString
]

{ #category : 'accessing' }
SPXFileWiring >> shimCode [

	^ 3
]

{ #category : 'accessing' }
SPXFileWiring >> shimPath [

	^ path
]
