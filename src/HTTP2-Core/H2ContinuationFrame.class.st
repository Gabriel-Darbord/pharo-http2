"
I carry the rest of a block of headers that does not fit in one frame (RFC 9113, 6.10). I come only right after a HEADERS frame, or after another one of me, of the same stream.
"
Class {
	#name : 'H2ContinuationFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'fragment'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
H2ContinuationFrame class >> typeCode [

	^ 9
]

{ #category : 'accessing' }
H2ContinuationFrame class >> typeName [

	^ 'CONTINUATION'
]

{ #category : 'accessing' }
H2ContinuationFrame >> fragment [

	^ fragment
]

{ #category : 'testing' }
H2ContinuationFrame >> isContinuation [

	^ true
]

{ #category : 'testing' }
H2ContinuationFrame >> isEndOfBlock [

	^ self hasFlag: 4
]

{ #category : 'accessing' }
H2ContinuationFrame >> payloadSize [

	^ fragment size
]

{ #category : 'reading' }
H2ContinuationFrame >> readPayload: aByteArray [

	fragment := aByteArray
]

{ #category : 'dispatching' }
H2ContinuationFrame >> receivedBy: aConnection [
	"H2FrameReader takes those that follow a HEADERS frame."

	H2ConnectionError protocolError: 'CONTINUATION without HEADERS before it'
]

{ #category : 'writing' }
H2ContinuationFrame >> writePayloadOn: aBuffer [

	aBuffer nextPutAll: fragment
]
