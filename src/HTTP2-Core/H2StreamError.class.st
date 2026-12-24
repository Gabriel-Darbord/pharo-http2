"
I end one stream: the other side gets an RST_STREAM frame with my code (RFC 9113, 5.4.2). The other streams of the connection go on.

	H2StreamError signalCode: H2ErrorCode protocolError text: 'The request has no path' streamId: 1
"
Class {
	#name : 'H2StreamError',
	#superclass : 'H2ProtocolError',
	#instVars : [
		'streamId'
	],
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'signaling' }
H2StreamError class >> protocolError: aString streamId: aStreamId [

	^ self signalCode: H2ErrorCode protocolError text: aString streamId: aStreamId
]

{ #category : 'signaling' }
H2StreamError class >> signalCode: anInteger text: aString streamId: aStreamId [

	^ self new
		  code: anInteger;
		  streamId: aStreamId;
		  signal: aString
]

{ #category : 'accessing' }
H2StreamError >> streamId [

	^ streamId
]

{ #category : 'accessing' }
H2StreamError >> streamId: anInteger [

	streamId := anInteger
]
