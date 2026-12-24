"
I am the server side of TLS on one connection. My context chooses the protocol.

	session := aServerTLSContext newSession.
	session receive: bytes count: bytes size.
	session handshake
"
Class {
	#name : 'H2ServerTLSSession',
	#superclass : 'H2TLSSession',
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'private' }
H2ServerTLSSession >> handshakeOn: address [

	^ self ssl accept: address
]

{ #category : 'private' }
H2ServerTLSSession >> protocolFailure [

	^ self failureText: 'The client does not ask for HTTP/2 in the TLS handshake (ALPN)'
]
