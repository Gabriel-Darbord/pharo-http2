"
I say that my sender takes no new streams, and why (RFC 9113, 6.8). My last stream is the highest one that it has looked at: what came after it can be sent again on another connection.

	H2GoAwayFrame lastStreamId: 7 code: H2ErrorCode noError text: ''
"
Class {
	#name : 'H2GoAwayFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'lastStreamId',
		'code',
		'text'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2GoAwayFrame class >> lastStreamId: anInteger code: aCode text: aString [

	^ self new
		  lastStreamId: anInteger;
		  code: aCode;
		  text: aString;
		  yourself
]

{ #category : 'accessing' }
H2GoAwayFrame class >> typeCode [

	^ 7
]

{ #category : 'accessing' }
H2GoAwayFrame class >> typeName [

	^ 'GOAWAY'
]

{ #category : 'reading' }
H2GoAwayFrame >> checkStreamId [

	self checkNoStreamId
]

{ #category : 'accessing' }
H2GoAwayFrame >> code [

	^ code
]

{ #category : 'accessing' }
H2GoAwayFrame >> code: anInteger [

	code := anInteger
]

{ #category : 'accessing' }
H2GoAwayFrame >> detail [

	^ '{1}, last stream {2}' format: {
			  (H2ErrorCode nameOf: code).
			  lastStreamId }
]

{ #category : 'accessing' }
H2GoAwayFrame >> lastStreamId [

	^ lastStreamId
]

{ #category : 'accessing' }
H2GoAwayFrame >> lastStreamId: anInteger [

	lastStreamId := anInteger
]

{ #category : 'accessing' }
H2GoAwayFrame >> payloadSize [

	^ 8 + text size
]

{ #category : 'reading' }
H2GoAwayFrame >> readPayload: aByteArray [

	aByteArray size < 8 ifTrue: [ H2ConnectionError frameSizeError: 'GOAWAY has a wrong size' ].
	lastStreamId := self uint31At: 1 in: aByteArray.
	code := self uint32At: 5 in: aByteArray.
	text := (aByteArray allButFirst: 8) asString
]

{ #category : 'dispatching' }
H2GoAwayFrame >> receivedBy: aConnection [

	aConnection receiveGoAway: self
]

{ #category : 'accessing' }
H2GoAwayFrame >> text [
	"For the people who look for the reason. Each character is one byte, as it was sent."

	^ text
]

{ #category : 'accessing' }
H2GoAwayFrame >> text: aString [

	text := aString
]

{ #category : 'writing' }
H2GoAwayFrame >> writePayloadOn: aBuffer [

	aBuffer
		uint32: lastStreamId;
		uint32: code;
		nextPutAll: text asByteArray
]
