"
I am the server side of TLS of an H2TestTLSContext. I take a client of any protocol.
"
Class {
	#name : 'H2TestTLSSession',
	#superclass : 'H2ServerTLSSession',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'private' }
H2TestTLSSession >> acceptsProtocol: aStringOrNil [

	^ true
]
