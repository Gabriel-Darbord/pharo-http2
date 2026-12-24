"
I allow the other side to send more bytes of a body, on one stream or on the whole connection (RFC 9113, 6.9).

	H2WindowUpdateFrame streamId: 1 increment: 65536
"
Class {
	#name : 'H2WindowUpdateFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'increment'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2WindowUpdateFrame class >> streamId: anInteger increment: count [

	^ self new
		  streamId: anInteger;
		  increment: count;
		  yourself
]

{ #category : 'accessing' }
H2WindowUpdateFrame class >> typeCode [

	^ 8
]

{ #category : 'accessing' }
H2WindowUpdateFrame class >> typeName [

	^ 'WINDOW_UPDATE'
]

{ #category : 'reading' }
H2WindowUpdateFrame >> checkStreamId [
	"I can belong to a stream, or to the connection."

	
]

{ #category : 'accessing' }
H2WindowUpdateFrame >> detail [

	^ increment
]

{ #category : 'accessing' }
H2WindowUpdateFrame >> increment [

	^ increment
]

{ #category : 'accessing' }
H2WindowUpdateFrame >> increment: anInteger [

	increment := anInteger
]

{ #category : 'accessing' }
H2WindowUpdateFrame >> payloadSize [

	^ 4
]

{ #category : 'reading' }
H2WindowUpdateFrame >> readPayload: aByteArray [

	self checkSizeOf: aByteArray is: 4.
	increment := self uint31At: 1 in: aByteArray
]

{ #category : 'dispatching' }
H2WindowUpdateFrame >> receivedBy: aConnection [

	aConnection receiveWindowUpdate: self
]

{ #category : 'writing' }
H2WindowUpdateFrame >> writePayloadOn: aBuffer [

	aBuffer uint32: increment
]
