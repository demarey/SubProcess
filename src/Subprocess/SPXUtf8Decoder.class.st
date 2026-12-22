"
I decode the output of a Child Process, which arrives in pieces. I read UTF-8: a character cut in two by a read is kept until its remaining bytes arrive.

A byte that is not valid UTF-8 was written in something else. I read it in my fallback, the code page of the system on Windows (see OSPlatform>>#subprocessFallbackEncoder), where many tools do not write UTF-8. Without a fallback, or if the fallback does not define it, it becomes the Unicode replacement character. I never signal an error.
"
Class {
	#name : 'SPXUtf8Decoder',
	#superclass : 'Object',
	#instVars : [
		'incomplete',
		'utf8',
		'fallback'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'decoding' }
SPXUtf8Decoder class >> decodeAll: bytes [

	^ self new decodeAll: bytes
]

{ #category : 'decoding' }
SPXUtf8Decoder class >> withoutLineEnd: aLine [

	(aLine endsWith: String crlf) ifTrue: [ ^ aLine allButLast: 2 ].
	(aLine endsWith: String lf) ifTrue: [ ^ aLine allButLast ].
	^ aLine
]

{ #category : 'instance creation' }
SPXUtf8Decoder class >> fallback: aZnCharacterEncoderOrNil [

	^ self new setFallback: aZnCharacterEncoderOrNil
]

{ #category : 'decoding' }
SPXUtf8Decoder >> decode: bytes [
	"Answer the text of the characters that are complete so far"

	^ self decode: bytes keepingACutCharacter: true
]

{ #category : 'private' }
SPXUtf8Decoder >> characterForInvalidByte: aByte [

	fallback ifNil: [ ^ self replacementCharacter ].
	^ [ (fallback decodeBytes: (ByteArray with: aByte)) first ]
		  on: ZnCharacterEncodingError
		  do: [ :error | self replacementCharacter ]
]

{ #category : 'decoding' }
SPXUtf8Decoder >> decodeAll: bytes [
	"Answer the text of bytes that nothing follows"

	^ (self decode: bytes) , self finish
]

{ #category : 'decoding' }
SPXUtf8Decoder >> decodeLine: bytes [
	"Answer the text of one whole line, without its line end"

	^ self class withoutLineEnd: (self decodeAll: bytes)
]

{ #category : 'decoding' }
SPXUtf8Decoder >> finish [
	"No more bytes will come: answer what the kept ones decode to"

	^ self decode: #[  ] keepingACutCharacter: false
]

{ #category : 'initialization' }
SPXUtf8Decoder >> initialize [

	super initialize.
	incomplete := #[  ].
	utf8 := ZnUTF8Encoder new.
	fallback := OSPlatform current subprocessFallbackEncoder
]

{ #category : 'private' }
SPXUtf8Decoder >> replacementCharacter [

	^ Character value: 16rFFFD
]

{ #category : 'initialization' }
SPXUtf8Decoder >> setFallback: aZnCharacterEncoderOrNil [

	fallback := aZnCharacterEncoderOrNil
]

{ #category : 'private' }
SPXUtf8Decoder >> decode: bytes keepingACutCharacter: aBoolean [
	"Nearly all output is valid UTF-8, which is much faster to decode as a whole. Only what is not needs to be looked at character by character."

	| all |
	all := incomplete , bytes.
	incomplete := #[  ].
	^ [ utf8 decodeBytes: all ]
		  on: ZnCharacterEncodingError
		  do: [ :error | self decodeByCharacter: all keepingACutCharacter: aBoolean ]
]

{ #category : 'private' }
SPXUtf8Decoder >> decodeByCharacter: all keepingACutCharacter: aBoolean [

	| stream |
	stream := all readStream.
	^ String streamContents: [ :text |
		  [ stream atEnd ] whileFalse: [
			  | start |
			  start := stream position.
			  [ text nextPut: (utf8 nextFromStream: stream) ]
				  on: ZnCharacterEncodingError
				  do: [ :error |
					  (aBoolean and: [ error isKindOf: ZnIncomplete ])
						  ifTrue: [
							  incomplete := all allButFirst: start.
							  stream setToEnd ]
						  ifFalse: [
							  stream position: start + 1.
							  text nextPut: (self characterForInvalidByte: (all at: start + 1)) ] ] ] ]
]
