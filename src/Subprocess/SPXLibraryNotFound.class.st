"
I am signalled when the Shim cannot be loaded at all: no library is next to the image and the VM ships none, or the one found cannot be opened. My message names the library, says how to get one, and ends with the reason the VM gave.
"
Class {
	#name : 'SPXLibraryNotFound',
	#superclass : 'SPXError',
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPXLibraryNotFound class >> signalFor: aLibraryName because: anError [

	| explanation |
	explanation := aLibraryName asFileReference exists
		ifTrue: [ 'the file exists, but the system cannot open it. It may be damaged, built for another processor, or need another library that is missing.' ]
		ifFalse: [ 'it is neither next to the image nor shipped with this VM. Use a Pharo VM that ships it, or load the Subprocess baseline again to download it.' ].
	^ self signal: 'The Subprocess C library ' , aLibraryName , ' could not be loaded: ' , explanation , ' ('
		  , anError messageText asString , ')'
]
