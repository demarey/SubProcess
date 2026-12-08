"
I am an SPXSubprocessLibrary whose C library is nowhere: no such file is next to the image or shipped with any VM. Tests use me to see what loading a missing library does.
"
Class {
	#name : 'SPXMissingLibrary',
	#superclass : 'SPXSubprocessLibrary',
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'accessing - platform' }
SPXMissingLibrary >> macLibraryName [

	^ 'libspx_missing.dylib'
]

{ #category : 'accessing - platform' }
SPXMissingLibrary >> unixLibraryName [

	^ 'libspx_missing.so'
]

{ #category : 'accessing - platform' }
SPXMissingLibrary >> win32LibraryName [

	^ 'spx_missing.dll'
]
