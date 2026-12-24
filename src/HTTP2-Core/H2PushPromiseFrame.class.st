"
I would announce an answer that nobody has asked for (RFC 9113, 6.6). A client of this library forbids me in its SETTINGS, and no server may receive me. So I always end the connection.
"
Class {
	#name : 'H2PushPromiseFrame',
	#superclass : 'H2Frame',
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
H2PushPromiseFrame class >> typeCode [

	^ 5
]

{ #category : 'accessing' }
H2PushPromiseFrame class >> typeName [

	^ 'PUSH_PROMISE'
]

{ #category : 'accessing' }
H2PushPromiseFrame >> payloadSize [
	"Nobody keeps my payload."

	^ 0
]

{ #category : 'reading' }
H2PushPromiseFrame >> readPayload: aByteArray [

	H2ConnectionError protocolError: 'PUSH_PROMISE was not allowed'
]

{ #category : 'dispatching' }
H2PushPromiseFrame >> receivedBy: aConnection [

	self shouldNotImplement
]

{ #category : 'writing' }
H2PushPromiseFrame >> writePayloadOn: aBuffer [

	self shouldNotImplement
]
