"
I am a frame of a type that RFC 9113 does not have. Extensions of HTTP/2 use such types, and who does not know them has to ignore them (RFC 9113, 5.5).
"
Class {
	#name : 'H2UnknownFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'typeCode',
		'payload'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'reading' }
H2UnknownFrame >> checkStreamId [
	"An extension decides that."

	
]

{ #category : 'accessing' }
H2UnknownFrame >> payloadSize [

	^ payload size
]

{ #category : 'reading' }
H2UnknownFrame >> readPayload: aByteArray [

	payload := aByteArray
]

{ #category : 'dispatching' }
H2UnknownFrame >> receivedBy: aConnection [

	aConnection receiveUnknown: self
]

{ #category : 'accessing' }
H2UnknownFrame >> typeCode [

	^ typeCode
]

{ #category : 'accessing' }
H2UnknownFrame >> typeCode: anInteger [

	typeCode := anInteger
]

{ #category : 'accessing' }
H2UnknownFrame >> typeName [

	^ 'type ' , typeCode printString
]

{ #category : 'writing' }
H2UnknownFrame >> writePayloadOn: aBuffer [

	aBuffer nextPutAll: payload
]
