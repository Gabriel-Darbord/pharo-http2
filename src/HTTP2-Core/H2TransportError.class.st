"
I say that the bytes of a connection cannot come or go any more: the other side has closed it, or the network has failed.
"
Class {
	#name : 'H2TransportError',
	#superclass : 'H2Error',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'ending' }
H2TransportError >> endConnection: aConnection [

	aConnection breakWith: messageText
]
