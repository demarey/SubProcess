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

{ #category : '*Subprocess' }
WinPlatform >> subprocessAnsiCodePage [

	^ self ffiCall: #( uint GetACP #( ) ) library: 'kernel32.dll'
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessEncoderForCodePage: aNumber [
	"nil for a code page Pharo has no encoder for"

	| name |
	name := 'cp' , aNumber printString.
	^ (ZnCharacterEncoder knownEncodingIdentifiers includes: name)
		  ifTrue: [ ZnCharacterEncoder newForEncoding: name ]
		  ifFalse: [ nil ]
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessFallbackEncoder [
	"Many Windows tools write the ANSI code page of the system instead of UTF-8"

	^ [ self subprocessEncoderForCodePage: self subprocessAnsiCodePage ]
		  on: Error
		  do: [ :error | nil ]
]
