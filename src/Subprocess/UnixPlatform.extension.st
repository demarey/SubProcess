Extension { #name : 'UnixPlatform' }

{ #category : '*Subprocess' }
UnixPlatform >> subprocessGlibcVersion [

	^ self ffiCall: #( String gnu_get_libc_version #( ) ) library: 'libc.so.6'
]

{ #category : '*Subprocess' }
UnixPlatform >> subprocessMinimumSystem [
	"On Linux the Shim depends on the version of the C library, not of the kernel. Before 2.24, posix_spawn does not report a program that is missing. Setting a working directory needs 2.29: the Shim itself says so when it cannot."

	^ SPXSystemVersion named: 'glibc' version: '2.24'
]

{ #category : '*Subprocess' }
UnixPlatform >> subprocessSystemVersion [
	"nil where the C library is not glibc"

	^ [ SPXSystemVersion named: 'glibc' version: self subprocessGlibcVersion ]
		  on: Error
		  do: [ :error | nil ]
]
