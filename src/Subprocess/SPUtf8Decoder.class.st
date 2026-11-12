"
I decode UTF-8 bytes that arrive in pieces: a character cut in two by a read is kept until its remaining bytes arrive. Bytes that are not valid UTF-8 become the Unicode replacement character instead of an error.
"
Class {
	#name : 'SPUtf8Decoder',
	#superclass : 'Object',
	#instVars : [
		'incomplete'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'decoding' }
SPUtf8Decoder class >> decodeAll: bytes [

	^ self new decodeLeniently: bytes
]

{ #category : 'private' }
SPUtf8Decoder >> completePrefixSizeOf: bytes [
	"How many leading bytes hold only whole characters: a character is at most 4 bytes, so only the last 3 can start one that is cut"

	bytes size to: (bytes size - 2 max: 1) by: -1 do: [ :index |
		| expected |
		expected := self sequenceSizeStartedBy: (bytes at: index).
		expected > 1 ifTrue: [
			^ bytes size - index + 1 < expected
				  ifTrue: [ index - 1 ]
				  ifFalse: [ bytes size ] ] ].
	^ bytes size
]

{ #category : 'decoding' }
SPUtf8Decoder >> decode: bytes [
	"Answer the text of the characters that are complete so far"

	| all complete |
	all := incomplete , bytes.
	complete := self completePrefixSizeOf: all.
	incomplete := all allButFirst: complete.
	^ self decodeLeniently: (all first: complete)
]

{ #category : 'private' }
SPUtf8Decoder >> decodeLeniently: bytes [

	^ [ ZnUTF8Encoder new decodeBytes: bytes ]
		  on: ZnInvalidUTF8
		  do: [ :invalid | invalid resume: self replacementCodePoint ]
]

{ #category : 'decoding' }
SPUtf8Decoder >> finish [
	"No more bytes will come: answer what the kept ones decode to"

	| rest |
	rest := self decodeLeniently: incomplete.
	incomplete := #[  ].
	^ rest
]

{ #category : 'initialization' }
SPUtf8Decoder >> initialize [

	super initialize.
	incomplete := #[  ]
]

{ #category : 'private' }
SPUtf8Decoder >> replacementCodePoint [

	^ 16rFFFD
]

{ #category : 'private' }
SPUtf8Decoder >> sequenceSizeStartedBy: aByte [
	"1 for a byte that does not start a multi-byte character"

	aByte >= 16rF0 ifTrue: [ ^ 4 ].
	aByte >= 16rE0 ifTrue: [ ^ 3 ].
	aByte >= 16rC0 ifTrue: [ ^ 2 ].
	^ 1
]
