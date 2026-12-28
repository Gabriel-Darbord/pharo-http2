"
I send a request or an answer of Zinc on an H2Stream.

	(H2MessageWriter request: (ZnRequest get: 'http://localhost/items') scheme: 'http') writeOn: stream.
	(H2MessageWriter response: (ZnResponse ok: (ZnEntity text: 'Hello'))) writeOn: stream

HTTP/2 has no place for the headers that speak of an HTTP/1.1 connection, such as Connection and Transfer-Encoding. I leave them out. A body whose length nobody knows simply ends with its last frame.

I check the headers before anything is sent: H2MalformedMessage says what is wrong.

- leading: the pseudo-headers, which say what the first line of an HTTP/1.1 message says.
"
Class {
	#name : 'H2MessageWriter',
	#superclass : 'Object',
	#instVars : [
		'message',
		'leading',
		'listClass',
		'headers'
	],
	#category : 'HTTP2-Core-Zinc',
	#package : 'HTTP2-Core',
	#tag : 'Zinc'
}

{ #category : 'private' }
H2MessageWriter class >> connectionNames [
	"Headers that mean something only between the two ends of an HTTP/1.1 connection, or that a pseudo-header replaces."

	^ H2HeaderList connectionHeaderNames , #( 'host' 'http2-settings' 'te' )
]

{ #category : 'instance creation' }
H2MessageWriter class >> message: aZnMessage leading: associations checkedBy: aHeaderListClass [

	^ self basicNew initializeMessage: aZnMessage leading: associations checkedBy: aHeaderListClass
]

{ #category : 'private' }
H2MessageWriter class >> pathOf: aZnRequest [
	"With the query. A ZnUrl writes the star of OPTIONS, which means the whole server, as a path."

	| path |
	path := aZnRequest uri copy
		        fragment: nil;
		        pathQueryFragmentPrintString.
	^ (path = '/*' and: [ aZnRequest method = 'OPTIONS' ])
		  ifTrue: [ '*' ]
		  ifFalse: [ path ]
]

{ #category : 'instance creation' }
H2MessageWriter class >> request: aZnRequest scheme: aString [

	^ self
		  message: aZnRequest
		  leading: {
				  (':method' -> aZnRequest method).
				  (':scheme' -> aString).
				  (':authority' -> (aZnRequest headers singleAt: 'Host' ifAbsent: [ aZnRequest uri authority ])).
				  (':path' -> (self pathOf: aZnRequest)) }
		  checkedBy: H2RequestHeaders
]

{ #category : 'instance creation' }
H2MessageWriter class >> response: aZnResponse [

	^ self message: aZnResponse leading: { (':status' -> aZnResponse code asString) } checkedBy: H2ResponseHeaders
]

{ #category : 'private' }
H2MessageWriter >> checkedHeaders [

	| list |
	list := Array streamContents: [ :stream |
			        leading do: [ :each | stream nextPut: (HPACKHeader name: each key value: each value) ].
			        self fieldsDo: [ :name :value | stream nextPut: (self headerNamed: name value: value) ] ].
	^ (listClass from: list) headers
]

{ #category : 'private' }
H2MessageWriter >> entityWriter [
	"Without Transfer-Encoding, for the chunks belong to HTTP/1.1."

	| fields |
	fields := message headers copy.
	fields removeKey: 'Transfer-Encoding' ifAbsent: [ ].
	^ ZnEntityWriter new
		  headers: fields;
		  yourself
]

{ #category : 'private' }
H2MessageWriter >> fieldsDo: aBlock [

	| dropped |
	dropped := self class connectionNames , self namesInConnectionHeader.
	self hasWrongLength ifTrue: [ dropped := dropped copyWith: 'content-length' ].
	message headersDo: [ :key :value |
			| name |
			name := key asLowercase.
			(dropped includes: name) ifFalse: [ aBlock value: name value: value asString trimBoth ] ]
]

{ #category : 'private' }
H2MessageWriter >> hasWrongLength [
	"Zinc writes nil or an old length when the entity does not know its own, and the length before the compression."

	| length |
	length := message headers singleAt: 'Content-Length' ifAbsent: [ ^ false ].
	^ (length asString allSatisfy: #isDigit) not or: [
		  message hasEntity and: [ message entity contentLength isNil or: [ self entityWriter isGzipped ] ] ]
]

{ #category : 'private' }
H2MessageWriter >> headerNamed: aName value: aString [
	"Secrets stay out of the tables. A short cookie could be guessed from what the compression does with it (RFC 7541, 7.1.3)."

	((#( 'authorization' 'proxy-authorization' ) includes: aName) or: [
		 (#( 'cookie' 'set-cookie' ) includes: aName) and: [ aString size < 20 ] ]) ifTrue: [
		^ HPACKHeader sensitiveName: aName value: aString ].
	^ HPACKHeader name: aName value: aString
]

{ #category : 'accessing' }
H2MessageWriter >> headers [
	"HPACKHeaders, the pseudo-headers first. Signals H2MalformedMessage."

	^ headers ifNil: [ headers := self checkedHeaders ]
]

{ #category : 'initialization' }
H2MessageWriter >> initializeMessage: aZnMessage leading: associations checkedBy: aHeaderListClass [

	self initialize.
	message := aZnMessage.
	leading := associations.
	listClass := aHeaderListClass
]

{ #category : 'private' }
H2MessageWriter >> namesInConnectionHeader [
	"There can be several of these headers."

	| values |
	values := OrderedCollection new.
	message headersDo: [ :key :value | (key sameAs: 'connection') ifTrue: [ values add: value asString ] ].
	^ H2HeaderList connectionOptionsIn: values
]

{ #category : 'writing' }
H2MessageWriter >> writeBodyOn: anH2Stream [
	"What comes after the headers. Waits while the other side does not read."

	(message hasEntity or: [ anH2Stream hasTrailersToSend ]) ifFalse: [ ^ self ].
	message hasEntity ifTrue: [ self writeEntityOn: anH2Stream ].
	anH2Stream finishBody
]

{ #category : 'private' }
H2MessageWriter >> writeEntityOn: anH2Stream [
	"The writer of Zinc compresses the body when the headers say gzip."

	| out |
	out := H2BodyWriteStream on: anH2Stream.
	self entityWriter
		stream: out;
		writeEntity: message entity.
	out flush
]

{ #category : 'writing' }
H2MessageWriter >> writeHeadersOn: anH2Stream [

	anH2Stream sendHeaders: self headers endStream: (message hasEntity or: [ anH2Stream hasTrailersToSend ]) not
]

{ #category : 'writing' }
H2MessageWriter >> writeOn: anH2Stream [
	"What is in memory goes out in one piece. A body from elsewhere, and trailers that a block has yet to find, can take their time, and the headers must not wait for them."

	(anH2Stream hasTrailersToSend or: [ message hasEntity and: [ message entity isHeldInMemory not ] ])
		ifTrue: [ self writePiecesOn: anH2Stream ]
		ifFalse: [ anH2Stream sendTogether: [ self writePiecesOn: anH2Stream ] ]
]

{ #category : 'private' }
H2MessageWriter >> writePiecesOn: anH2Stream [

	self writeHeadersOn: anH2Stream.
	self writeBodyOn: anH2Stream
]
