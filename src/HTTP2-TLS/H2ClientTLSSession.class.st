"
I am the client side of TLS on one connection. I tell the server which name I want and which protocol I speak (ALPN, RFC 7301), and check its certificate as the H2ClientTLSSettings ask.

	session := H2ClientTLSSettings new context newSessionFor: 'example.com' speaking: 'h2'.
	session handshake. ""false: I need an answer of the server first""

When the authorities come from a file, OpenSSL checks the certificate during the handshake. When the system judges it, on macOS and Windows, I ask an H2SystemTrust at the end of the handshake, and look at the name myself. This is the only time that I wait. #handshake answers true, and I carry data, only after that.

- serverName: the name or the address that the certificate must have;
- protocol: the only one that I offer;
- secondsToWait: how long the system may take to judge the certificate.
"
Class {
	#name : 'H2ClientTLSSession',
	#superclass : 'H2TLSSession',
	#instVars : [
		'serverName',
		'protocol',
		'secondsToWait'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2ClientTLSSession class >> context: anH2ClientTLSContext serverName: aString protocol: aProtocolName [

	^ self basicNew initializeContext: anH2ClientTLSContext serverName: aString protocol: aProtocolName
]

{ #category : 'testing' }
H2ClientTLSSession class >> isAddress: aServerName [
	"An IPv6 address has colons, and no name has. OpenSSL 1.1 would also take a name that starts with four numbers for an address."

	| parts |
	(aServerName includes: $:) ifTrue: [ ^ true ].
	parts := aServerName splitOn: $..
	^ parts size = 4 and: [ parts allSatisfy: [ :each | each isAllDigits ] ]
]

{ #category : 'private' }
H2ClientTLSSession >> acceptsProtocol: aStringOrNil [
	"HTTP/1.1 is what a server speaks that chooses nothing."

	^ (aStringOrNil ifNil: [ 'http/1.1' ]) = protocol
]

{ #category : 'constants' }
H2ClientTLSSession >> addressMismatch [
	"X509_V_ERR_IP_ADDRESS_MISMATCH"

	^ 64
]

{ #category : 'private - checking' }
H2ClientTLSSession >> certificatesOf: address [
	"The bytes of all that the server has sent, its own certificate first"

	| stack |
	stack := self ssl chainOfConnection: address.
	stack isNull ifTrue: [ ^ #(  ) ].
	^ (0 to: (self crypto sizeOfStack: stack) - 1) collect: [ :index | self crypto derOf: (self crypto stack: stack at: index) ]
]

{ #category : 'private' }
H2ClientTLSSession >> checkCertificate [
	"When a process is stopped while it waits for the system, the failure stays, and no data can go to a server that was not checked."

	| trust certificates mismatch refusal |
	trust := context systemTrust ifNil: [ ^ self ].
	failure := self failureText: 'The certificate of the server was not checked'.
	self whileOpen: [ :address |
			certificates := self certificatesOf: address.
			mismatch := self mismatchOf: address ].
	refusal := mismatch ifNil: [ trust refusalOf: certificates from: serverName within: secondsToWait ].
	failure := refusal ifNotNil: [ self failureText: (self refusalTextFor: refusal) ].
	failure ifNotNil: [ self dropOutput ].
	self checkFailure
]

{ #category : 'private' }
H2ClientTLSSession >> dropOutput [
	"OpenSSL has made the last message of the handshake already. A server that I refuse does not get it, so its handshake fails too."

	[ (self takeOutputInto: (ByteArray new: 4096)) > 0 ] whileTrue
]

{ #category : 'private' }
H2ClientTLSSession >> handshakeOn: address [

	^ self ssl connect: address
]

{ #category : 'constants' }
H2ClientTLSSession >> hostFlags [

	^ self neverCheckSubject + self noPartialWildcards
]

{ #category : 'constants' }
H2ClientTLSSession >> hostNameMismatch [
	"X509_V_ERR_HOSTNAME_MISMATCH"

	^ 62
]

{ #category : 'initialization' }
H2ClientTLSSession >> initialize [

	super initialize.
	secondsToWait := 10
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

	^ self class isAddress: serverName
]

{ #category : 'private' }
H2ClientTLSSession >> isProtocolRefusal: error [

	^ self crypto isNoProtocolError: error
]

{ #category : 'private - checking' }
H2ClientTLSSession >> mismatchOf: address [
	"Answers what is wrong with the names of the certificate, or nil. The rules are those of a check by OpenSSL, so that they are the same on all systems."

	| stack certificate bytes |
	stack := self ssl chainOfConnection: address.
	(stack isNull or: [ (self crypto sizeOfStack: stack) < 1 ]) ifTrue: [ ^ 'it has shown none' ].
	certificate := self crypto stack: stack at: 0.
	bytes := serverName utf8Encoded.
	^ self isAddress
		  ifTrue: [
				  (self crypto checkAddress: bytes , #[ 0 ] flags: self hostFlags certificate: certificate) = 1 ifFalse: [
					  self crypto verifyErrorText: self addressMismatch ] ]
		  ifFalse: [
				  (self crypto
					   checkHost: bytes
					   size: bytes size
					   flags: self hostFlags
					   certificate: certificate) = 1 ifFalse: [ self crypto verifyErrorText: self hostNameMismatch ] ]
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

	^ self refusalTextFor: ((self unknownAuthorityResults includes: verifyResult)
			   ifTrue: [ 'no trusted authority has signed it, ' ]
			   ifFalse: [ '' ]) , (self crypto verifyErrorText: verifyResult)
]

{ #category : 'private' }
H2ClientTLSSession >> refusalTextFor: aString [

	^ 'The certificate of the server is refused for {1}: {2}' format: {
			  serverName.
			  aString }
]

{ #category : 'handshake' }
H2ClientTLSSession >> secondsToWait: aNumber [

	secondsToWait := aNumber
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
		trustEachGivenCertificate: parameters;
		setHostFlags: self hostFlags verifyParameters: parameters.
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
