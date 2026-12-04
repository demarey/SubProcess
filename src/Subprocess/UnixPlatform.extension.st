Extension { #name : 'UnixPlatform' }

{ #category : '*Subprocess' }
UnixPlatform >> subprocessGlibcVersion [

	^ self ffiCall: #( String gnu_get_libc_version #( ) ) library: 'libc.so.6'
]

{ #category : '*Subprocess' }
UnixPlatform >> subprocessMinimumSystem [
	"On Linux the Shim depends on the version of the C library, not of the kernel"

	^ SPXSystemVersion named: 'glibc' version: '2.29'
]

{ #category : '*Subprocess' }
UnixPlatform >> subprocessSystemVersion [
	"nil where the C library is not glibc"

	^ [ SPXSystemVersion named: 'glibc' version: self subprocessGlibcVersion ]
		  on: Error
		  do: [ :error | nil ]
]
