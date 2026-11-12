Class {
	#name : 'SPLibraryInstallerTest',
	#superclass : 'TestCase',
	#instVars : [
		'directory',
		'downloads'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPLibraryInstallerTest >> install: anInstaller [

	anInstaller ensureInstalledIn: directory downloadingWith: [ :url :file |
		downloads add: url.
		file writeStreamDo: [ :stream | stream nextPutAll: 'library' ] ]
]

{ #category : 'running' }
SPLibraryInstallerTest >> setUp [

	super setUp.
	directory := FileSystem memory root.
	downloads := OrderedCollection new
]

{ #category : 'tests' }
SPLibraryInstallerTest >> testDownloadsTheLibraryOfThePlatformNextToTheImage [

	self install: (SPLibraryInstaller platform: MacOSXPlatform new architecture: 'arm64' version: '1.2.0').
	self assert: downloads asArray equals: #( 'https://github.com/demarey/CSubProcess/releases/download/v1.2.0/subprocess_shim-macosx-arm64.dylib' ).
	self assert: (directory / 'libsubprocess_shim.dylib') exists
]

{ #category : 'tests' }
SPLibraryInstallerTest >> testEachPlatformHasItsOwnLibrary [

	| linux windows |
	linux := SPLibraryInstaller platform: UnixPlatform new architecture: 'x86_64' version: '1.2.0'.
	windows := SPLibraryInstaller platform: WinPlatform new architecture: 'aarch64' version: '1.2.0'.
	self assert: linux assetName equals: 'subprocess_shim-unix-x64.so'.
	self assert: linux libraryFileName equals: 'libsubprocess_shim.so'.
	self assert: windows assetName equals: 'subprocess_shim-windows-arm64.dll'.
	self assert: windows libraryFileName equals: 'subprocess_shim.dll'
]

{ #category : 'tests' }
SPLibraryInstallerTest >> testKeepsALibraryThatIsAlreadyThere [

	(directory / 'libsubprocess_shim.so') writeStreamDo: [ :stream | stream nextPutAll: 'mine' ].
	self install: (SPLibraryInstaller platform: UnixPlatform new architecture: 'x86_64' version: '1.2.0').
	self assert: downloads isEmpty.
	self assert: (directory / 'libsubprocess_shim.so') contents equals: 'mine'
]

{ #category : 'tests' }
SPLibraryInstallerTest >> testThereIsAnInstallerForThisImage [

	| installer |
	installer := SPLibraryInstaller current.
	self assert: (installer downloadUrl beginsWith: 'https://github.com/demarey/CSubProcess/releases/download/v').
	self assert: installer libraryFileName equals: SubProcessLibrary uniqueInstance libraryName
]
