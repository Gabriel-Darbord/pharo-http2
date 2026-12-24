"
I am the client side of TLS on one connection. I tell the server which name I want and which protocol I speak (ALPN, RFC 7301), and check its certificate as the H2ClientTLSSettings ask.

	session := H2ClientTLSSettings new context newSessionFor: 'example.com' speaking: 'h2'.
	session handshake. ""false: I need an answer of the server first""

- serverName: the name or the address that the certificate must have;
- protocol: the only one that I offer.
"
Class {
	#name : 'H2ClientTLSSession',
	#superclass : 'H2TLSSession',
	#instVars : [
		'serverName',
		'protocol'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2ClientTLSSession class >> context: anH2ClientTLSContext serverName: aString protocol: aProtocolName [

	^ self basicNew initializeContext: anH2ClientTLSContext serverName: aString protocol: aProtocolName
]

{ #category : 'private' }
H2ClientTLSSession >> acceptsProtocol: aStringOrNil [
	"HTTP/1.1 is what a server speaks that chooses nothing."

	^ (aStringOrNil ifNil: [ 'http/1.1' ]) = protocol
]

{ #category : 'private' }
H2ClientTLSSession >> failureFor: error [
	"Only the handshake checks a certificate."

	| result |
	isEstablished ifTrue: [ ^ super failureFor: error ].
	(self crypto isNoProtocolError: error) ifTrue: [ ^ self protocolFailure ].
	result := context isVerifying
		          ifTrue: [ self ssl verifyResultOfConnection: handle address ]
		          ifFalse: [ 0 ].
	^ result = 0
		  ifTrue: [ super failureFor: error ]
		  ifFalse: [ self failureText: (self refusalText: result) ]
]

{ #category : 'private' }
H2ClientTLSSession >> handshakeOn: address [

	^ self ssl connect: address
]

{ #category : 'initialization' }
H2ClientTLSSession >> initializeContext: anH2TLSContext serverName: aString protocol: aProtocolName [

	serverName := aString.
	protocol := aProtocolName.
	(anH2TLSContext isVerifying and: [ serverName isEmpty ]) ifTrue: [
		H2TLSError signal: 'The server has no name that its certificate could have' ].
	self initializeContext: anH2TLSContext
]

{ #category : 'private - opening' }
H2ClientTLSSession >> isAddress [
	"An IPv6 address has colons, and no name has. OpenSSL 1.1 would also take a name that starts with four numbers for an address."

	| parts |
	(serverName includes: $:) ifTrue: [ ^ true ].
	parts := serverName splitOn: $..
	^ parts size = 4 and: [ parts allSatisfy: [ :each | each isAllDigits ] ]
]

{ #category : 'constants' }
H2ClientTLSSession >> neverCheckSubject [
	"X509_CHECK_FLAG_NEVER_CHECK_SUBJECT. The names are in the subject alternative names, and Go and the browsers look only there."

	^ 16r20
]

{ #category : 'constants' }
H2ClientTLSSession >> noPartialWildcards [
	"X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS. A star stands for a whole part of a name."

	^ 4
]

{ #category : 'private' }
H2ClientTLSSession >> offeredProtocols [
	"The size of each name, then the name."

	^ { protocol size } asByteArray , protocol asByteArray
]

{ #category : 'constants' }
H2ClientTLSSession >> partialChain [
	"X509_V_FLAG_PARTIAL_CHAIN. A certificate that the user trusts is trusted, also when it is not an authority. Go does the same."

	^ 16r80000
]

{ #category : 'private' }
H2ClientTLSSession >> prepareSide [

	| offered |
	offered := self offeredProtocols.
	(self ssl setProtocols: offered size: offered size connection: handle address) = 0 ifFalse: [
		^ 'OpenSSL cannot offer a protocol to the server' ].
	^ self setServerName
]

{ #category : 'private' }
H2ClientTLSSession >> protocolFailure [

	^ H2NotSupported new
		  code: H2ErrorCode http11Required;
		  messageText: ('The server does not speak {1} on this port' format: { (protocol = 'h2'
						    ifTrue: [ 'HTTP/2' ]
						    ifFalse: [ 'HTTP/1.1' ]) });
		  yourself
]

{ #category : 'private' }
H2ClientTLSSession >> refusalText: verifyResult [
	"What OpenSSL says of an authority that is not trusted is hard to understand."

	^ 'The certificate of the server is refused for {1}: {2}{3}' format: {
			  serverName.
			  ((self unknownAuthorityResults includes: verifyResult)
				   ifTrue: [ 'no trusted authority has signed it, ' ]
				   ifFalse: [ '' ]).
			  (self crypto verifyErrorText: verifyResult) }
]

{ #category : 'constants' }
H2ClientTLSSession >> setHostName [
	"SSL_CTRL_SET_TLSEXT_HOSTNAME"

	^ 55
]

{ #category : 'private - opening' }
H2ClientTLSSession >> setServerName [
	"The server is told a name, for it can have several certificates. An address is not told (RFC 6066, 3)."

	| parameters bytes isSet |
	serverName ifEmpty: [ ^ nil ].
	parameters := self ssl verifyParametersOfConnection: handle address.
	self crypto
		setFlags: self partialChain verifyParameters: parameters;
		setHostFlags: self neverCheckSubject + self noPartialWildcards verifyParameters: parameters.
	bytes := serverName utf8Encoded.
	isSet := self isAddress
		         ifTrue: [ (self crypto setAddress: bytes , #[ 0 ] verifyParameters: parameters) = 1 ]
		         ifFalse: [
		         (self crypto setHost: bytes size: bytes size verifyParameters: parameters) = 1 and: [
			         self tellServerName: bytes , #[ 0 ] ] ].
	^ isSet
		  ifTrue: [ nil ]
		  ifFalse: [ 'This is not the name of a server: ' , serverName ]
]

{ #category : 'private - opening' }
H2ClientTLSSession >> tellServerName: bytes [

	^ (self ssl
		   controlConnection: handle address
		   command: self setHostName
		   number: 0
		   pointer: bytes) = 1
]

{ #category : 'constants' }
H2ClientTLSSession >> unknownAuthorityResults [
	"X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT, X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN, X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY, X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE, and X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT"

	^ #( 18 19 20 21 2 )
]
