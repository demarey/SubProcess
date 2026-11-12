Extension { #name : 'WinPlatform' }

{ #category : '*Subprocess' }
WinPlatform >> subprocessShellArgumentsFor: aString [

	^ { '/c'. aString }
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessShellProgram [

	^ 'cmd.exe'
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessMinimumSystem [

	^ SPSystemVersion named: 'Windows' version: '10.0'
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessSystemVersion [

	^ [ SPSystemVersion named: 'Windows' version: self version ]
		  on: Error
		  do: [ :error | nil ]
]
