Class {
	#name : 'SPXLineCallbackSinkTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXLineCallbackSinkTest >> testLinesThatAreNotUtf8AreReadInTheFallbackOfItsDecoder [
	"As on Windows, whose fallback is the code page of the system. The second line is UTF-8: each line is read for itself."

	| lines done sink |
	lines := OrderedCollection new.
	done := Semaphore new.
	sink := SPXLineCallbackSink
		        callback: [ :line |
			        lines add: line.
			        done signal ]
		        deliveries: SPXDeliveryQueue new
		        decoder: (SPXUtf8Decoder fallback: 'cp1252' asZnCharacterEncoder).
	sink accept: ('été' , String crlf encodeWith: 'cp1252').
	sink accept: ('thé' , String lf) utf8Encoded.
	sink accept: ('né' encodeWith: 'cp1252').
	sink end.
	3 timesRepeat: [ self deny: (done waitTimeoutMilliseconds: 2000) ].
	self assert: lines asArray equals: #( 'été' 'thé' 'né' )
]
