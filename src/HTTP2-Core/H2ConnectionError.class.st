"
I end a connection: the other side gets a GOAWAY frame with my code and my text (RFC 9113, 5.4.1).

	H2ConnectionError signalCode: H2ErrorCode protocolError text: 'DATA on a stream that is not open'
"
Class {
	#name : 'H2ConnectionError',
	#superclass : 'H2ProtocolError',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'signaling' }
H2ConnectionError class >> enhanceYourCalm: aString [

	^ self signalCode: H2ErrorCode enhanceYourCalm text: aString
]

{ #category : 'signaling' }
H2ConnectionError class >> frameSizeError: aString [

	^ self signalCode: H2ErrorCode frameSizeError text: aString
]

{ #category : 'signaling' }
H2ConnectionError class >> protocolError: aString [

	^ self signalCode: H2ErrorCode protocolError text: aString
]

{ #category : 'signaling' }
H2ConnectionError class >> signalCode: anInteger text: aString [

	^ self new
		  code: anInteger;
		  signal: aString
]

{ #category : 'ending' }
H2ConnectionError >> endConnection: aConnection [

	aConnection endWithCode: code text: messageText
]
