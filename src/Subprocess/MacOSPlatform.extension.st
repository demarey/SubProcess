Extension { #name : 'MacOSPlatform' }

{ #category : '*Subprocess' }
MacOSPlatform >> subprocessMinimumSystem [

	^ SPXSystemVersion named: 'macOS' version: '10.15'
]

{ #category : '*Subprocess' }
MacOSPlatform >> subprocessSysctl: aName into: aByteArray length: aLengthHolder new: aNullPointer length: zero [

	^ self
		  ffiCall: #( int sysctlbyname #( String aName , void * aByteArray , void * aLengthHolder , void * aNullPointer , size_t zero ) )
		  library: 'libSystem.dylib'
]

{ #category : '*Subprocess' }
MacOSPlatform >> subprocessSystemVersion [
	"The version of macOS, asked from the system: #version does not answer it"

	| text length |
	text := ByteArray new: 32.
	length := ByteArray new: 8.
	length uint64AtOffset: 0 put: text size.
	^ [
	  self
		  subprocessSysctl: 'kern.osproductversion'
		  into: text
		  length: length
		  new: ExternalAddress null
		  length: 0.
	  SPXSystemVersion named: 'macOS' version: (text first: (length uint64AtOffset: 0) - 1) asString ]
		  on: Error
		  do: [ :error | nil ]
]
