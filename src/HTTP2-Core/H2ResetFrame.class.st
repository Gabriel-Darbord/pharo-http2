"
I end one stream at once (RST_STREAM; RFC 9113, 6.4). My code is one of H2ErrorCode.

	H2ResetFrame streamId: 1 code: H2ErrorCode cancel
"
Class {
	#name : 'H2ResetFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'code'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2ResetFrame class >> streamId: anInteger code: aCode [

	^ self new
		  streamId: anInteger;
		  code: aCode;
		  yourself
]

{ #category : 'accessing' }
H2ResetFrame class >> typeCode [

	^ 3
]

{ #category : 'accessing' }
H2ResetFrame class >> typeName [

	^ 'RST_STREAM'
]

{ #category : 'accessing' }
H2ResetFrame >> code [

	^ code
]

{ #category : 'accessing' }
H2ResetFrame >> code: anInteger [

	code := anInteger
]

{ #category : 'accessing' }
H2ResetFrame >> detail [

	^ H2ErrorCode nameOf: code
]

{ #category : 'accessing' }
H2ResetFrame >> payloadSize [

	^ 4
]

{ #category : 'reading' }
H2ResetFrame >> readPayload: aByteArray [

	self checkSizeOf: aByteArray is: 4.
	code := self uint32At: 1 in: aByteArray
]

{ #category : 'dispatching' }
H2ResetFrame >> receivedBy: aConnection [

	aConnection receiveReset: self
]

{ #category : 'writing' }
H2ResetFrame >> writePayloadOn: aBuffer [

	aBuffer uint32: code
]
