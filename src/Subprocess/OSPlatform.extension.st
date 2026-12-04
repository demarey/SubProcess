Extension { #name : 'OSPlatform' }

{ #category : '*Subprocess' }
OSPlatform >> subprocessShellArgumentsFor: aString [
	"The arguments that make my shell run the command line aString"

	^ self subclassResponsibility
]

{ #category : '*Subprocess' }
OSPlatform >> subprocessShellProgram [
	"The program that is my shell"

	^ self subclassResponsibility
]

{ #category : '*Subprocess' }
OSPlatform >> subprocessMinimumSystem [
	"The oldest system of my kind that the Shim supports, as an SPXSystemVersion; nil if it supports none"

	^ nil
]

{ #category : '*Subprocess' }
OSPlatform >> subprocessSystemVersion [
	"What this system has, to compare with #subprocessMinimumSystem; nil if it cannot be found out"

	^ nil
]

{ #category : '*Subprocess' }
OSPlatform >> subprocessFallbackEncoder [
	"How to read a byte of output that is not valid UTF-8; nil if nothing better than a replacement character is known"

	^ nil
]
