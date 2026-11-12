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
