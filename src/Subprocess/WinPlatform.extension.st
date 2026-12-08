Extension { #name : 'WinPlatform' }

{ #category : '*Subprocess' }
WinPlatform >> subprocessShellCommandFor: aString [
	"cmd.exe does not parse its command line like the C runtime, so the line is handed over verbatim: /s makes it run what follows /c once the outer quotes are removed, and /d keeps AutoRun commands of the registry out. The console is switched to UTF-8 first, so that the tools that write in the code page of their console write UTF-8. With & the exit code is the one of aString."

	^ ((SPXCommand program: 'cmd.exe') arguments: { '/d'. '/s'. '/c'. '"chcp 65001>nul & ' , aString , '"' })
		  passArgumentsVerbatim;
		  yourself
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessMinimumSystem [

	^ SPXSystemVersion named: 'Windows' version: '10.0'
]

{ #category : '*Subprocess' }
WinPlatform >> subprocessSystemVersion [

	^ [ SPXSystemVersion named: 'Windows' version: self version ]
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
