"
I am the server side of TLS for a server that does not speak HTTP/2, that is old, or that is strange.

	H2TestTLSContext certificate: anH2TestCertificate answering: #refused newestVersion: 16r0304.
	H2TestTLSContext settings: anH2ServerTLSSettings answering: #none newestVersion: 16r0303

- answerBlock: runs in the middle of the handshake, when a client offers h2, and answers the number that OpenSSL gets. #refused ends the handshake, #none says nothing about the protocol, and #chosen takes h2. Another client gets http/1.1;
- callback: what OpenSSL calls;
- newestVersion: 16r0304 is TLS 1.3, 16r0303 is TLS 1.2, 16r0302 is TLS 1.1.
"
Class {
	#name : 'H2TestTLSContext',
	#superclass : 'H2ServerTLSContext',
	#instVars : [
		'newestVersion',
		'callback',
		'answerBlock'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestTLSContext class >> certificate: anH2TestCertificate answering: aSymbol newestVersion: anInteger [

	^ self
		  settings: (H2ServerTLSSettings new
				   certificateFile: anH2TestCertificate file keyFile: anH2TestCertificate keyFile;
				   yourself)
		  answering: aSymbol
		  newestVersion: anInteger
]

{ #category : 'instance creation' }
H2TestTLSContext class >> settings: anH2ServerTLSSettings answering: aSymbol newestVersion: anInteger [
	"SSL_TLSEXT_ERR_OK, SSL_TLSEXT_ERR_ALERT_FATAL and SSL_TLSEXT_ERR_NOACK"

	| answer |
	answer := {
		          (#chosen -> 0).
		          (#refused -> 2).
		          (#none -> 3) } asDictionary at: aSymbol.
	^ self settings: anH2ServerTLSSettings answeringWith: [ answer ] newestVersion: anInteger
]

{ #category : 'instance creation' }
H2TestTLSContext class >> settings: anH2ServerTLSSettings answeringWith: aBlock newestVersion: anInteger [

	^ self basicNew initializeSettings: anH2ServerTLSSettings answeringWith: aBlock newestVersion: anInteger
]

{ #category : 'private' }
H2TestTLSContext >> choose: chosen size: chosenSize from: offered size: offeredSize [
	"The first name is h2, or it can only be http/1.1."

	| answer |
	(H2ServerTLSContext positionOfProtocolIn: (offered copyFrom: 1 to: offeredSize)) = 0 ifFalse: [
			answer := answerBlock value.
			answer = 0 ifFalse: [ ^ answer ] ].
	chosen pointerAt: 1 put: offered + 1.
	chosenSize unsignedByteAt: 1 put: (offered unsignedByteAt: 1).
	^ 0
]

{ #category : 'private' }
H2TestTLSContext >> chooseProtocols [

	callback := FFICallback
		            signature:
		            #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize #, void #* argument ) )
		            block: [ :connection :chosen :chosenSize :offered :offeredSize :argument |
				            self
					            choose: chosen
					            size: chosenSize
					            from: offered
					            size: offeredSize ].
	self ssl setProtocolCallback: callback argument: ExternalAddress null context: self address
]

{ #category : 'initialization' }
H2TestTLSContext >> initializeSettings: anH2ServerTLSSettings answeringWith: aBlock newestVersion: anInteger [

	answerBlock := aBlock.
	newestVersion := anInteger.
	self initializeSettings: anH2ServerTLSSettings stamps: #(  )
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
