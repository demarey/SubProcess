Class {
	#name : 'SPXLibraryInstallerTest',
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
SPXLibraryInstallerTest >> install: anInstaller [

	anInstaller ensureInstalledIn: directory downloadingWith: [ :url :file |
		downloads add: url.
		file writeStreamDo: [ :stream | stream nextPutAll: 'library' ] ]
]

{ #category : 'running' }
SPXLibraryInstallerTest >> setUp [

	super setUp.
	directory := FileSystem memory root.
	downloads := OrderedCollection new
]

{ #category : 'tests' }
SPXLibraryInstallerTest >> testDownloadsTheLibraryOfThePlatformNextToTheImage [

	self install: (SPXLibraryInstaller platform: MacOSXPlatform new architecture: 'arm64' version: '1.2.0').
	self assert: downloads asArray equals: #( 'https://github.com/pharo-project/SubProcess/releases/download/v1.2.0/spx_subprocess-macosx-arm64.dylib' ).
	self assert: (directory / 'libspx_subprocess.dylib') exists
]

{ #category : 'tests' }
SPXLibraryInstallerTest >> testEachPlatformHasItsOwnLibrary [

	| linux windows |
	linux := SPXLibraryInstaller platform: UnixPlatform new architecture: 'x86_64' version: '1.2.0'.
	windows := SPXLibraryInstaller platform: WinPlatform new architecture: 'aarch64' version: '1.2.0'.
	self assert: linux assetName equals: 'spx_subprocess-unix-x64.so'.
	self assert: linux libraryFileName equals: 'libspx_subprocess.so'.
	self assert: windows assetName equals: 'spx_subprocess-windows-arm64.dll'.
	self assert: windows libraryFileName equals: 'spx_subprocess.dll'
]

{ #category : 'tests' }
SPXLibraryInstallerTest >> testKeepsALibraryThatIsAlreadyThere [

	(directory / 'libspx_subprocess.so') writeStreamDo: [ :stream | stream nextPutAll: 'mine' ].
	self install: (SPXLibraryInstaller platform: UnixPlatform new architecture: 'x86_64' version: '1.2.0').
	self assert: downloads isEmpty.
	self assert: (directory / 'libspx_subprocess.so') contents equals: 'mine'
]

{ #category : 'tests' }
SPXLibraryInstallerTest >> testThereIsAnInstallerForThisImage [

	| installer |
	installer := SPXLibraryInstaller current.
	self assert: (installer downloadUrl beginsWith: 'https://github.com/pharo-project/SubProcess/releases/download/v').
	self assert: installer libraryFileName equals: SPXSubprocessLibrary uniqueInstance libraryName asFileReference basename
]
