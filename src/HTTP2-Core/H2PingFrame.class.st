"
I ask whether the other side is still there (RFC 9113, 6.7). It sends my eight bytes back.

	H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]
"
Class {
	#name : 'H2PingFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'payload'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2PingFrame class >> payload: aByteArray [

	^ self new
		  payload: aByteArray;
		  yourself
]

{ #category : 'accessing' }
H2PingFrame class >> typeCode [

	^ 6
]

{ #category : 'accessing' }
H2PingFrame class >> typeName [

	^ 'PING'
]

{ #category : 'converting' }
H2PingFrame >> asAcknowledgment [

	^ (self class payload: payload) flags: 1
]

{ #category : 'reading' }
H2PingFrame >> checkStreamId [

	self checkNoStreamId
]

{ #category : 'accessing' }
H2PingFrame >> detail [

	^ self isAcknowledgment ifTrue: [ 'acknowledgment' ]
]

{ #category : 'testing' }
H2PingFrame >> isAcknowledgment [

	^ self hasFlag: 1
]

{ #category : 'accessing' }
H2PingFrame >> payload [

	^ payload
]

{ #category : 'accessing' }
H2PingFrame >> payload: aByteArray [

	payload := aByteArray
]

{ #category : 'accessing' }
H2PingFrame >> payloadSize [

	^ 8
]

{ #category : 'reading' }
H2PingFrame >> readPayload: aByteArray [

	self checkSizeOf: aByteArray is: 8.
	payload := aByteArray
]

{ #category : 'dispatching' }
H2PingFrame >> receivedBy: aConnection [

	self isAcknowledgment
		ifTrue: [ aConnection receivePingAcknowledgment: self ]
		ifFalse: [ aConnection receivePing: self ]
]

{ #category : 'writing' }
H2PingFrame >> writePayloadOn: aBuffer [

	aBuffer nextPutAll: payload
]
