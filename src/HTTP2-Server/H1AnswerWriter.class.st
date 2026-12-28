"
I write one answer as HTTP/1.1 (RFC 9112) into the H2Buffer of a connection.

	(H1AnswerWriter on: H2Buffer new)
		writeHeaders: {
				(HPACKHeader name: ':status' value: '200').
				(HPACKHeader name: 'content-length' value: '5') }
		isLast: false
		withTrailers: false
		endStream: false;
		writeBody: 'Hello' asByteArray;
		writeEnd

The client has to know where the body ends. The content-length says it when there is one. Without one the body goes out in chunks, and to a client of HTTP/1.0 it ends with the connection. After an answer of another size than it says, the client would take a part of the next answer for this one. I signal an H2ConnectionError then.

- isHead: the request was HEAD, so there is no body, whatever the headers say;
- isOld: the client speaks HTTP/1.0;
- rest: how many bytes have to come, or nil when nobody has said it;
- isWithoutBody: this answer never has one;
- isStarted: the headers are written;
- isLast: the headers say that the connection ends after this answer;
- isComplete: the end is written.

"
Class {
	#name : 'H1AnswerWriter',
	#superclass : 'Object',
	#instVars : [
		'buffer',
		'isHead',
		'isOld',
		'rest',
		'isChunked',
		'isWithoutBody',
		'isStarted',
		'isLast',
		'isComplete'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'instance creation' }
H1AnswerWriter class >> on: anH2Buffer [

	^ self basicNew initializeBuffer: anH2Buffer
]

{ #category : 'private' }
H1AnswerWriter >> framingFor: fields endStream: aBoolean [
	"The headers that say where the body ends, when these do not (RFC 9112, 6.3)."

	rest := fields detect: [ :each | each name = 'content-length' ] ifFound: [ :length | length value asInteger ] ifNone: [ nil ].
	rest ifNotNil: [ ^ #(  ) ].
	aBoolean ifTrue: [
			rest := 0.
			^ { (HPACKHeader name: 'content-length' value: '0') } ].
	isOld ifTrue: [ ^ #(  ) ].
	isChunked := true.
	^ { (HPACKHeader name: 'transfer-encoding' value: 'chunked') }
]

{ #category : 'initialization' }
H1AnswerWriter >> initializeBuffer: anH2Buffer [

	self initialize.
	buffer := anH2Buffer.
	isHead := isOld := isChunked := isWithoutBody := isStarted := isLast := isComplete := false
]

{ #category : 'testing' }
H1AnswerWriter >> isEndTold [
	"Whether the client knows that the answer is complete and that the connection ends after it, without having to see that end."

	^ isLast and: [ isComplete and: [ isWithoutBody or: [ isChunked or: [ rest isNotNil ] ] ] ]
]

{ #category : 'accessing' }
H1AnswerWriter >> isHead: aBoolean [

	isHead := aBoolean
]

{ #category : 'accessing' }
H1AnswerWriter >> isOld: aBoolean [

	isOld := aBoolean
]

{ #category : 'testing' }
H1AnswerWriter >> isStarted [
	"Whether the headers are written, so that what comes next is the body or trailers. An interim answer does not count."

	^ isStarted
]

{ #category : 'private' }
H1AnswerWriter >> signalWrongSize [

	H2ConnectionError signalCode: H2ErrorCode internalError text: 'The answer has another size than its content-length'
]

{ #category : 'writing' }
H1AnswerWriter >> writeBody: aByteArray [

	(isWithoutBody or: [ aByteArray isEmpty ]) ifTrue: [ ^ self ].
	isChunked ifTrue: [
			self writeLine: (aByteArray size printStringBase: 16).
			buffer nextPutAll: aByteArray.
			^ self writeLine: '' ].
	rest ifNotNil: [
			aByteArray size > rest ifTrue: [ self signalWrongSize ].
			rest := rest - aByteArray size ].
	buffer nextPutAll: aByteArray
]

{ #category : 'writing' }
H1AnswerWriter >> writeEnd [

	self writeEndWith: #(  )
]

{ #category : 'writing' }
H1AnswerWriter >> writeEndWith: trailers [
	"Only chunks have a place for trailers. Elsewhere nobody would find them, and they are left out (RFC 9110, 6.5.1)."

	isComplete := true.
	isWithoutBody ifTrue: [ ^ self ].
	(rest isNotNil and: [ rest > 0 ]) ifTrue: [ self signalWrongSize ].
	isChunked ifFalse: [ ^ self ].
	self
		writeLine: '0';
		writeFields: trailers
]

{ #category : 'private' }
H1AnswerWriter >> writeFields: headers [

	headers do: [ :each |
			self
				writeText: each name;
				writeText: ': ';
				writeLine: each value ].
	self writeLine: ''
]

{ #category : 'writing' }
H1AnswerWriter >> writeHeaders: headers isLast: lastBoolean withTrailers: trailersBoolean endStream: endBoolean [
	"The headers are HPACKHeaders, :status first. After the last answer the connection ends."

	| code fields |
	code := headers first value asInteger.
	self writeStatus: code.
	fields := headers allButFirst.
	code < 200 ifFalse: [
			isStarted := true.
			isLast := lastBoolean.
			isWithoutBody := isHead or: [ #( 204 304 ) includes: code ].
			(code = 204 or: [ trailersBoolean and: [ isHead not ] ]) ifTrue: [
				fields := fields reject: [ :each | each name = 'content-length' ] ].
			isWithoutBody ifFalse: [ fields := fields , (self framingFor: fields endStream: endBoolean) ].
			lastBoolean ifTrue: [ fields := fields copyWith: (HPACKHeader name: 'connection' value: 'close') ] ].
	self writeFields: fields.
	endBoolean ifTrue: [ self writeEnd ]
]

{ #category : 'private' }
H1AnswerWriter >> writeLine: aString [

	self writeText: aString.
	buffer uint16: 16r0D0A
]

{ #category : 'private' }
H1AnswerWriter >> writeStatus: anInteger [

	self
		writeText: 'HTTP/1.1 ';
		writeText: anInteger asString;
		writeText: ' ';
		writeLine: (ZnConstants httpStatusCodes at: anInteger ifAbsent: [ '' ])
]

{ #category : 'private' }
H1AnswerWriter >> writeText: aString [

	buffer nextPutAll: aString asByteArray
]
