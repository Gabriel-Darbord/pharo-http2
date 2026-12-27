"
I say that the other side has broken a rule of HTTP/2, or has reached a limit. My code is the one of H2ErrorCode that the other side is told.

My subclasses say what ends: H2ConnectionError the connection, H2StreamError one stream of it.
"
Class {
	#name : 'H2ProtocolError',
	#superclass : 'H2Error',
	#instVars : [
		'code'
	],
	#category : 'HTTP2-Transport-Errors',
	#package : 'HTTP2-Transport',
	#tag : 'Errors'
}

{ #category : 'accessing' }
H2ProtocolError >> code [

	^ code
]

{ #category : 'accessing' }
H2ProtocolError >> code: anInteger [

	code := anInteger
]

{ #category : 'testing' }
H2ProtocolError >> needsHTTP11 [

	^ code = H2ErrorCode http11Required
]

{ #category : 'signaling' }
H2ProtocolError >> signalAgain [

	^ self class new
		  code: code;
		  signal: messageText
]
