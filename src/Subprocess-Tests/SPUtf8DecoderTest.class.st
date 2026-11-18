"
I test decoding output that is UTF-8 when it can be, and otherwise read in the code page of the system, when it arrives in pieces.
"
Class {
	#name : 'SPUtf8DecoderTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPUtf8DecoderTest >> cp1252 [

	^ SPUtf8Decoder fallback: (ZnCharacterEncoder newForEncoding: 'cp1252')
]

{ #category : 'running' }
SPUtf8DecoderTest >> replacement [

	^ (Character value: 16rFFFD) asString
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testBytesThatAreNotUtf8AreReadInTheFallback [

	self assert: (self cp1252 decode: #[ 99 97 102 233 32 128 33 ]) equals: 'café €!'
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testUtf8IsNotTouchedByTheFallback [

	self assert: (self cp1252 decode: 'café €' utf8Encoded) equals: 'café €'
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testAByteTheFallbackDoesNotDefineBecomesTheReplacementCharacter [

	self assert: (self cp1252 decode: #[ 65 129 66 ]) equals: 'A' , self replacement , 'B'
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testWithoutFallbackInvalidBytesBecomeTheReplacementCharacter [

	self
		assert: ((SPUtf8Decoder fallback: nil) decode: #[ 97 255 98 ])
		equals: 'a' , self replacement , 'b'
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testACharacterCutByAReadIsDecodedOnce [

	| decoder encoded |
	decoder := self cp1252.
	encoded := 'aé' utf8Encoded.
	self assert: (decoder decode: (encoded first: 2)) equals: 'a'.
	self assert: (decoder decode: (encoded allButFirst: 2)) equals: 'é'.
	self assert: decoder finish equals: ''
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testAnInvalidSequenceAtTheEndOfAReadIsNotHeldBack [
	"A line of a tool that does not write UTF-8 must be available as soon as it is complete"

	self assert: (self cp1252 decode: #[ 233 10 ]) equals: 'é' , String lf
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testWhatIsStillCutAtTheEndIsReadInTheFallback [

	| decoder |
	decoder := self cp1252.
	self assert: (decoder decode: #[ 99 97 102 233 ]) equals: 'caf'.
	self assert: decoder finish equals: 'é'.
	self assert: decoder finish equals: ''
]

{ #category : 'tests' }
SPUtf8DecoderTest >> testAWholeOutputIsDecodedWithoutKeepingAnything [

	self assert: (SPUtf8Decoder decodeAll: 'café' utf8Encoded) equals: 'café'.
	self assert: (SPUtf8Decoder decodeAll: #[ 97 195 ]) size equals: 2
]

{ #category : 'tests - platforms' }
SPUtf8DecoderTest >> testOnlyWindowsHasAFallback [

	self assert: UnixPlatform new subprocessFallbackEncoder isNil.
	self assert: MacOSXPlatform new subprocessFallbackEncoder isNil
]

{ #category : 'tests - platforms' }
SPUtf8DecoderTest >> testTheFallbackOfWindowsIsItsCodePageWhenPharoKnowsIt [

	| platform |
	platform := WinPlatform new.
	self assert: ((platform subprocessEncoderForCodePage: 1252) decodeBytes: #[ 233 ]) equals: 'é'.
	self assert: (platform subprocessEncoderForCodePage: 932) isNil
]

{ #category : 'tests - platforms' }
SPUtf8DecoderTest >> testWindowsHasNoFallbackWhenItCannotBeAsked [

	OSPlatform current isWindows ifTrue: [ self skip: 'on Windows it can be asked' ].
	self assert: WinPlatform new subprocessFallbackEncoder isNil
]
