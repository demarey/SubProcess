Extension { #name : 'WinPlatform' }

{ #category : '*Subprocess' }
WinPlatform >> subprocessShellArgumentsFor: aString [

	^ { '/c'. aString }
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessShellProgram [

	^ 'cmd.exe'
]
