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

{ #category : 'private - ffi' }
SPXMissingLibrary >> spx_abi_version [
	"A function no library has. When the VM cannot open a library, it looks the function up in the libraries it has loaded already: once the real Shim is loaded, its spx_abi_version would be found."

	^ self ffiCall: #( int spx_missing_abi_version #( ) )
]
