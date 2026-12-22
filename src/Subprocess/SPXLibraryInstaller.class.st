"
I put the Shim binary for one platform and processor next to the image, by downloading it from the releases of github.com/pharo-project/SubProcess — unless a library is already there, which I never replace.

	SPXLibraryInstaller current ensureInstalled
"
Class {
	#name : 'SPXLibraryInstaller',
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
SPXLibraryInstaller class >> current [
	"The installer for the machine and the code of this image"

	^ self platform: OSPlatform current architecture: Smalltalk vm architectureName version: SPXSubprocessLibrary releaseVersion
]

{ #category : 'instance creation' }
SPXLibraryInstaller class >> platform: aPlatform architecture: anArchitectureName version: aVersionString [

	^ self new setPlatform: aPlatform architecture: anArchitectureName version: aVersionString
]

{ #category : 'accessing' }
SPXLibraryInstaller >> assetName [
	"The name of my binary among the files of a release"

	^ 'spx_subprocess-' , platform family asLowercase , '-' , self processorName , '.' , (self libraryFileName copyAfterLast: $.)
]

{ #category : 'private' }
SPXLibraryInstaller >> download: aUrl to: aFile [

	ZnClient new
		url: aUrl;
		downloadTo: aFile
]

{ #category : 'accessing' }
SPXLibraryInstaller >> downloadUrl [

	^ 'https://github.com/pharo-project/SubProcess/releases/download/v' , version , '/' , self assetName
]

{ #category : 'installing' }
SPXLibraryInstaller >> ensureInstalled [
	"Next to the image"

	self ensureInstalledIn: FileLocator imageDirectory downloadingWith: [ :url :file | self download: url to: file ]
]

{ #category : 'installing' }
SPXLibraryInstaller >> ensureInstalledIn: aDirectory downloadingWith: aBlock [
	"aBlock takes the URL to download and the file to download it to"

	| file |
	file := aDirectory / self libraryFileName.
	file exists ifFalse: [ aBlock value: self downloadUrl value: file ]
]

{ #category : 'accessing' }
SPXLibraryInstaller >> libraryFileName [
	"As SPXSubprocessLibrary names it for my platform. It answers a path when a library is already next to the image: only the file name counts here."

	^ (platform ffiLibraryName: SPXSubprocessLibrary uniqueInstance) asFileReference basename
]

{ #category : 'private' }
SPXLibraryInstaller >> processorName [
	"Processors go by several names; the released binaries use these two"

	^ (#( 'arm64' 'aarch64' ) includes: architecture asLowercase)
		  ifTrue: [ 'arm64' ]
		  ifFalse: [ 'x64' ]
]

{ #category : 'initialization' }
SPXLibraryInstaller >> setPlatform: aPlatform architecture: anArchitectureName version: aVersionString [

	platform := aPlatform.
	architecture := anArchitectureName.
	version := aVersionString
]
