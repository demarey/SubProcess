Extension { #name : 'AbstractUnixPlatform' }

{ #category : '*Subprocess' }
AbstractUnixPlatform >> subprocessShellCommandFor: aString [

	^ (SPXCommand program: '/bin/sh') arguments: { '-c'. aString }
]
