"
I carry the headers of a request or of an answer, or its trailers, compressed with HPACK (RFC 9113, 6.2). I open a stream.

	H2HeadersFrame streamId: 1 block: (HPACKEncoder new encode: { HPACKHeader name: ':status' value: '200' }) endStream: true

When my block is larger than one frame, the rest follows in CONTINUATION frames. H2FrameReader puts it together again, so a connection only sees whole blocks.
"
Class {
	#name : 'H2HeadersFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'block',
		'dependsOnItself',
		'headers'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2HeadersFrame class >> streamId: anInteger block: aByteArray endStream: aBoolean [

	^ self new
		  streamId: anInteger;
		  flags: (aBoolean
				   ifTrue: [ 5 ]
				   ifFalse: [ 4 ]);
		  block: aByteArray;
		  yourself
]

{ #category : 'accessing' }
H2HeadersFrame class >> typeCode [

	^ 1
]

{ #category : 'accessing' }
H2HeadersFrame class >> typeName [

	^ 'HEADERS'
]

{ #category : 'accessing' }
H2HeadersFrame >> block [
	"The compressed headers."

	^ block
]

{ #category : 'accessing' }
H2HeadersFrame >> block: aByteArray [

	block := aByteArray
]

{ #category : 'testing' }
H2HeadersFrame >> dependsOnItself [
	"The priorities of the first version of HTTP/2 mean nothing any more, except that this one is an error (RFC 7540, 5.3.1)."

	^ dependsOnItself
]

{ #category : 'accessing' }
H2HeadersFrame >> endBlock: aByteArray [
	"The CONTINUATION frames have come."

	block := aByteArray.
	flags := flags bitOr: 4
]

{ #category : 'accessing' }
H2HeadersFrame >> headers [
	"What my block says, once the connection has read it. A log can ask for it."

	^ headers
]

{ #category : 'accessing' }
H2HeadersFrame >> headers: aCollection [

	headers := aCollection
]

{ #category : 'initialization' }
H2HeadersFrame >> initialize [

	super initialize.
	dependsOnItself := false
]

{ #category : 'testing' }
H2HeadersFrame >> isEndOfBlock [

	^ self hasFlag: 4
]

{ #category : 'testing' }
H2HeadersFrame >> isEndOfStream [

	^ self hasFlag: 1
]

{ #category : 'testing' }
H2HeadersFrame >> isStartOfBlock [

	^ self isEndOfBlock not
]

{ #category : 'printing' }
H2HeadersFrame >> logContentOn: aStream for: aFrameLog [

	headers ifNotNil: [ aFrameLog showHeaders: headers on: aStream ]
]

{ #category : 'accessing' }
H2HeadersFrame >> payloadSize [

	^ block size
]

{ #category : 'reading' }
H2HeadersFrame >> readPayload: aByteArray [

	| padding start |
	padding := self paddingSizeIn: aByteArray.
	start := (self hasFlag: 16r8)
		         ifTrue: [ 2 ]
		         ifFalse: [ 1 ].
	(self hasFlag: 16r20) ifTrue: [
			start + 5 > (aByteArray size + 1) ifTrue: [ H2ConnectionError frameSizeError: 'HEADERS is too short' ].
			dependsOnItself := (self uint31At: start in: aByteArray) = streamId.
			start := start + 5 ].
	start + padding > (aByteArray size + 1) ifTrue: [ H2ConnectionError protocolError: 'HEADERS has more padding than bytes' ].
	block := aByteArray copyFrom: start to: aByteArray size - padding
]

{ #category : 'dispatching' }
H2HeadersFrame >> receivedBy: aConnection [

	aConnection receiveHeaders: self
]

{ #category : 'writing' }
H2HeadersFrame >> writeOn: aBuffer [
	"A block that is too large for one frame goes on in CONTINUATION frames. They all follow each other."

	| size position |
	size := block size min: self class maximumSize.
	self
		writeHeaderOn: aBuffer
		size: size
		type: self typeCode
		flags: (block size > size
				 ifTrue: [ flags - 4 ]
				 ifFalse: [ flags ]).
	aBuffer nextPutAll: block startingAt: 1 count: size.
	position := size.
	[ position < block size ] whileTrue: [
			size := block size - position min: self class maximumSize.
			self
				writeHeaderOn: aBuffer
				size: size
				type: H2ContinuationFrame typeCode
				flags: (position + size < block size
						 ifTrue: [ 0 ]
						 ifFalse: [ 4 ]).
			aBuffer nextPutAll: block startingAt: position + 1 count: size.
			position := position + size ]
]
