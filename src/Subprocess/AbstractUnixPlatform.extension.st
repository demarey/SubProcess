Extension { #name : 'AbstractUnixPlatform' }

{ #category : '*Subprocess' }
AbstractUnixPlatform >> subprocessShellArgumentsFor: aString [

	^ { '-c'. aString }
]

{ #category : '*Subprocess' }
AbstractUnixPlatform >> subprocessShellProgram [

	^ '/bin/sh'
]
