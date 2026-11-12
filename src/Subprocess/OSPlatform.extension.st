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
	"The oldest system of my kind that the Shim supports, as an SPSystemVersion; nil if it supports none"

	^ nil
]

{ #category : '*Subprocess' }
OSPlatform >> subprocessSystemVersion [
	"What this system has, to compare with #subprocessMinimumSystem; nil if it cannot be found out"

	^ nil
]
