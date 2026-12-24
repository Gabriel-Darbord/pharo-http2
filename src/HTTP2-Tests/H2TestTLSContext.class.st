"
I am the server side of TLS for a server that does not speak HTTP/2, or that is old.

	H2TestTLSContext certificate: anH2TestCertificate answering: #refused newestVersion: 16r0304

- protocolAnswer: #refused ends the handshake with a client that asks for h2, #none says nothing about it;
- newestVersion: 16r0304 is TLS 1.3, 16r0303 is TLS 1.2, 16r0302 is TLS 1.1.
"
Class {
	#name : 'H2TestTLSContext',
	#superclass : 'H2ServerTLSContext',
	#instVars : [
		'protocolAnswer',
		'newestVersion'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestTLSContext class >> certificate: anH2TestCertificate answering: aSymbol newestVersion: anInteger [

	^ self basicNew initializeCertificate: anH2TestCertificate answering: aSymbol newestVersion: anInteger
]

{ #category : 'private' }
H2TestTLSContext >> choose: chosen size: chosenSize from: offered size: offeredSize [
	"What is not h2 can only be http/1.1."

	(self positionOfProtocolIn: (offered copyFrom: 1 to: offeredSize)) = 0 ifFalse: [
			^ protocolAnswer = #refused
				  ifTrue: [ self refuse ]
				  ifFalse: [ self chooseNothing ] ].
	chosen pointerAt: 1 put: offered + 1.
	chosenSize unsignedByteAt: 1 put: offeredSize - 1.
	^ 0
]

{ #category : 'constants' }
H2TestTLSContext >> chooseNothing [
	"SSL_TLSEXT_ERR_NOACK"

	^ 3
]

{ #category : 'initialization' }
H2TestTLSContext >> initializeCertificate: anH2TestCertificate answering: aSymbol newestVersion: anInteger [

	protocolAnswer := aSymbol.
	newestVersion := anInteger.
	self
		initializeSettings: (H2ServerTLSSettings new
				 certificateFile: anH2TestCertificate file keyFile: anH2TestCertificate keyFile;
				 yourself)
		stamps: #(  )
]

{ #category : 'sessions' }
H2TestTLSContext >> newSession [

	^ H2TestTLSSession context: self
]

{ #category : 'private' }
H2TestTLSContext >> restrictProtocols [
	"OpenSSL 3 only speaks TLS 1.1 with the lowest level of security. 124 is SSL_CTRL_SET_MAX_PROTO_VERSION."

	| oldest |
	oldest := newestVersion min: self tls12.
	self ssl
		setCipherList: (self asCString: 'DEFAULT:@SECLEVEL=0') context: self address;
		controlContext: self address
		command: self setMinimumProtocol
		number: oldest
		pointer: ExternalAddress null;
		controlContext: self address
		command: 124
		number: newestVersion
		pointer: ExternalAddress null.
	^ nil
]
