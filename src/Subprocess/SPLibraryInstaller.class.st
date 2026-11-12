"
I put the Shim binary for one platform and processor next to the image, by downloading it from the releases of github.com/demarey/CSubProcess — unless a library is already there, which I never replace.

	SPLibraryInstaller current ensureInstalled
"
Class {
	#name : 'SPLibraryInstaller',
	#superclass : 'Object',
	#instVars : [
		'platform',
		'architecture',
		'version'
	],
	#category : 'Subprocess-Backend',
	#package : 'Subprocess',
	#tag : 'Backend'
}

{ #category : 'instance creation' }
SPLibraryInstaller class >> current [
	"The installer for the machine and the code of this image"

	^ self platform: OSPlatform current architecture: Smalltalk vm architectureName version: SubProcessLibrary releaseVersion
]

{ #category : 'instance creation' }
SPLibraryInstaller class >> platform: aPlatform architecture: anArchitectureName version: aVersionString [

	^ self new setPlatform: aPlatform architecture: anArchitectureName version: aVersionString
]

{ #category : 'accessing' }
SPLibraryInstaller >> assetName [
	"The name of my binary among the files of a release"

	^ 'subprocess_shim-' , platform family asLowercase , '-' , self processorName , '.' , (self libraryFileName copyAfterLast: $.)
]

{ #category : 'private' }
SPLibraryInstaller >> download: aUrl to: aFile [

	ZnClient new
		url: aUrl;
		downloadTo: aFile
]

{ #category : 'accessing' }
SPLibraryInstaller >> downloadUrl [

	^ 'https://github.com/demarey/CSubProcess/releases/download/v' , version , '/' , self assetName
]

{ #category : 'installing' }
SPLibraryInstaller >> ensureInstalled [
	"Next to the image"

	self ensureInstalledIn: FileLocator imageDirectory downloadingWith: [ :url :file | self download: url to: file ]
]

{ #category : 'installing' }
SPLibraryInstaller >> ensureInstalledIn: aDirectory downloadingWith: aBlock [
	"aBlock takes the URL to download and the file to download it to"

	| file |
	file := aDirectory / self libraryFileName.
	file exists ifFalse: [ aBlock value: self downloadUrl value: file ]
]

{ #category : 'accessing' }
SPLibraryInstaller >> libraryFileName [
	"As SubProcessLibrary names it for my platform"

	^ platform ffiLibraryName: SubProcessLibrary uniqueInstance
]

{ #category : 'private' }
SPLibraryInstaller >> processorName [
	"Processors go by several names; the released binaries use these two"

	^ (#( 'arm64' 'aarch64' ) includes: architecture asLowercase)
		  ifTrue: [ 'arm64' ]
		  ifFalse: [ 'x64' ]
]

{ #category : 'initialization' }
SPLibraryInstaller >> setPlatform: aPlatform architecture: anArchitectureName version: aVersionString [

	platform := aPlatform.
	architecture := anArchitectureName.
	version := aVersionString
]
