"
I say that the server does not speak HTTP/2. It only knows HTTP/1.1, or something else.

	[ (H2Client to: 'https://example.com') get: '/' ]
		on: H2NotSupported
		do: [ :error | ZnClient new get: 'https://example.com/' ]

H2Client>>#fallBackToZinc does the same without a word.
"
Class {
	#name : 'H2NotSupported',
	#superclass : 'H2ConnectionError',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'signaling' }
H2NotSupported class >> signalFor: aString [

	^ self signalCode: H2ErrorCode http11Required text: aString
]

{ #category : 'ending' }
H2NotSupported >> endConnection: aConnection [
	"The server would not understand a GOAWAY."

	aConnection breakBecause: (H2StreamEnded unprocessedCode: code text: messageText)
]
