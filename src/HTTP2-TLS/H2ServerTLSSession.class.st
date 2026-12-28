"
I am the server side of TLS on one connection. My context chooses the protocol.

	session := aServerTLSContext newSession.
	session receive: bytes count: bytes size.
	session handshake.
	session peerCertificate ""an H2TLSCertificate, or nil""

OpenSSL calls the image back in the middle of the handshake, to choose the protocol. A process that is terminated in there would leave OpenSSL half way through a function, with memory that is then freed. A server terminates processes, for example when it stops. So each step of the handshake runs in a process of its own, which nobody else knows, and the one that asked waits for it. It computes for some milliseconds and never waits for the network.
"
Class {
	#name : 'H2ServerTLSSession',
	#superclass : 'H2TLSSession',
	#instVars : [
		'peerCertificate'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'private' }
H2ServerTLSSession >> acceptsProtocol: aStringOrNil [
	"With HTTP/1.1 anything is right here: my context has chosen it, and a client that does not ask speaks HTTP/1.1."

	^ context acceptsHTTP11 or: [ super acceptsProtocol: aStringOrNil ]
]

{ #category : 'handshake' }
H2ServerTLSSession >> handshake [
	"See the comment of the class for the process. An error there would end it, or an image without a window, so it comes back here as my failure."

	| done |
	isEstablished ifTrue: [ ^ true ].
	self checkFailure.
	done := Semaphore new.
	[
		[
			super handshake.
			self keepCertificate ]
			on: Error
			do: [ :error | failure ifNil: [ failure := self failureText: error description ] ].
		done signal ] forkAt: Processor activePriority named: 'HTTP/2 server TLS handshake'.
	done wait.
	self isFree ifTrue: [ H2TransportError signal: 'The connection is closed' ].
	self checkFailure.
	^ isEstablished
]

{ #category : 'private' }
H2ServerTLSSession >> handshakeOn: address [

	^ self ssl accept: address
]

{ #category : 'private' }
H2ServerTLSSession >> isProtocolRefusal: error [

	^ self crypto isNoCommonProtocolError: error
]

{ #category : 'private' }
H2ServerTLSSession >> keepCertificate [
	"Who handles a request can ask after the client has left."

	(isEstablished and: [ context isVerifying ]) ifTrue: [ peerCertificate := super peerCertificate ]
]

{ #category : 'accessing' }
H2ServerTLSSession >> peerCertificate [
	"What the client has shown, an H2TLSCertificate, or nil. I know it once the handshake is finished, and also when I am freed."

	^ peerCertificate
]

{ #category : 'private' }
H2ServerTLSSession >> protocolFailure [

	^ self failureText: (context acceptsHTTP11
			   ifTrue: [ 'The client asks for neither HTTP/2 nor HTTP/1.1 in the TLS handshake (ALPN)' ]
			   ifFalse: [ 'The client does not ask for HTTP/2 in the TLS handshake (ALPN)' ])
]

{ #category : 'private' }
H2ServerTLSSession >> refusalText: verifyResult [

	^ 'The certificate of the client is refused: ' , (self crypto verifyErrorText: verifyResult)
]
