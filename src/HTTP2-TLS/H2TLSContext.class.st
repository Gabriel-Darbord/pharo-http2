"
I am what the connections with the same H2TLSSettings share: an SSL_CTX of OpenSSL, with the certificate and the key. My subclasses are the two sides, H2ClientTLSContext and H2ServerTLSContext.

I signal an H2TLSError when OpenSSL is not found, or when a file of the settings cannot be used. So a wrong setting is known before the first connection.

I allow TLS 1.2 and 1.3 only. With TLS 1.2 I offer only what HTTP/2 allows (RFC 9113, 9.2.2), and never negotiate again.

- handle: the H2OpenSSLHandle of the SSL_CTX;
- stamps: what the files were when I read them.
"
Class {
	#name : 'H2TLSContext',
	#superclass : 'Object',
	#instVars : [
		'settings',
		'handle',
		'stamps'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSContext class >> settings: anH2TLSSettings stamps: anArray [

	^ self basicNew initializeSettings: anH2TLSSettings stamps: anArray
]

{ #category : 'constants' }
H2TLSContext >> addChainCertificate [
	"SSL_CTRL_CHAIN_CERT. With 1 for the number, the context keeps a reference of its own."

	^ 89
]

{ #category : 'accessing' }
H2TLSContext >> address [

	^ handle address
]

{ #category : 'private' }
H2TLSContext >> asCString: aString [

	^ aString utf8Encoded , #[ 0 ]
]

{ #category : 'private' }
H2TLSContext >> asPath: aFileReferenceOrString [

	^ aFileReferenceOrString
		  ifNil: [ ExternalAddress null ]
		  ifNotNil: [ self asCString: aFileReferenceOrString asFileReference fullName ]
]

{ #category : 'constants' }
H2TLSContext >> ciphers [
	"Of TLS 1.2. Those of TLS 1.3 are a list of their own."

	^ 'ECDHE+AESGCM:ECDHE+CHACHA20'
]

{ #category : 'private' }
H2TLSContext >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'initialization' }
H2TLSContext >> initializeSettings: anH2TLSSettings stamps: anArray [

	| problem |
	self initialize.
	settings := anH2TLSSettings.
	stamps := anArray.
	H2OpenSSLLibrary version. "signals when there is none"
	problem := H2OpenSSLLibrary critical: [ self open ].
	problem ifNotNil: [
			handle free.
			H2TLSError signal: problem ]
]

{ #category : 'testing' }
H2TLSContext >> isFree [
	"Whether the memory of OpenSSL is gone, for example because the image was started again."

	^ handle isFree
]

{ #category : 'testing' }
H2TLSContext >> isUsableWith: anArray [
	"Whether the files are still those that I read, and the image has not been started again since"

	^ handle isFree not and: [ stamps = anArray ]
]

{ #category : 'testing' }
H2TLSContext >> isVerifying [
	"Whether the certificate of the other side is checked."

	^ self subclassResponsibility
]

{ #category : 'testing' }
H2TLSContext >> isVerifyingWithOpenSSL [
	"Whether OpenSSL does this check, during the handshake."

	^ self isVerifying
]

{ #category : 'private' }
H2TLSContext >> loadAuthorities [
	"Say whom the other side's certificate must come from."

	self subclassResponsibility
]

{ #category : 'private' }
H2TLSContext >> loadCertificate [
	"The first certificate is that of this side. The others are between it and its authority."

	| certificate |
	certificate := settings certificate ifNil: [ ^ nil ].
	^ (self
		   problem: ('The certificate cannot be read from {1}' format: { certificate origin })
		   with: certificate
		   unlessSucceeds: [ self useCertificatesOf: certificate ]) ifNil: [ self loadKey: settings key ]
]

{ #category : 'private' }
H2TLSContext >> loadKey: aKey [

	^ self
		  problem: ('The key cannot be read from {1}, or does not belong to the certificate' format: { aKey origin })
		  with: aKey
		  unlessSucceeds: [
				  aKey valueWithAddress: [ :key |
						  (self ssl useKey: key context: self address) = 1
							  ifTrue: [ self ssl checkPrivateKeyOfContext: self address ]
							  ifFalse: [ 0 ] ] ]
]

{ #category : 'private' }
H2TLSContext >> method [
	"What OpenSSL calls the side that I play."

	^ self subclassResponsibility
]

{ #category : 'constants' }
H2TLSContext >> noRenegotiation [
	"SSL_OP_NO_RENEGOTIATION"

	^ 16r40000000
]

{ #category : 'private' }
H2TLSContext >> open [
	"Answers what is wrong, or nil. None of these signals an error, for OpenSSL is held meanwhile."

	self crypto clearErrors.
	handle := H2OpenSSLHandle
		          on: (self ssl newContext: self method)
		          library: self ssl
		          freeSelector: #freeContext:
		          owner: self.
	handle isFree ifTrue: [ ^ 'OpenSSL does not start: ' , self crypto firstErrorText ].
	^ self restrictProtocols ifNil: [ self prepareSide ifNil: [ self loadCertificate ] ]
]

{ #category : 'private' }
H2TLSContext >> prepareSide [
	"What only one side needs. Answers what is wrong, or nil."

	^ self subclassResponsibility
]

{ #category : 'private' }
H2TLSContext >> problem: aString unlessSucceeds: aBlock [
	"Most functions of OpenSSL answer 1 when they succeed. Answers nil then, and the text with the reason otherwise."

	self crypto clearErrors.
	aBlock value = 1 ifTrue: [ ^ nil ].
	^ '{1}: {2}' format: {
			  aString.
			  self crypto firstErrorText }
]

{ #category : 'private' }
H2TLSContext >> problem: aString with: aPemOrKey unlessSucceeds: aBlock [
	"OpenSSL 3 gives no text when a file is missing."

	^ aPemOrKey obstacle ifNil: [ self problem: aString unlessSucceeds: aBlock ] ifNotNil: [ :obstacle |
			  '{1}: {2}' format: {
					  aString.
					  obstacle } ]
]

{ #category : 'private' }
H2TLSContext >> restrictProtocols [

	self ssl setOptions: self noRenegotiation context: self address.
	^ (self problem: 'OpenSSL does not support TLS 1.2' unlessSucceeds: [
			   self ssl
				   controlContext: self address
				   command: self setMinimumProtocol
				   number: self tls12
				   pointer: ExternalAddress null ]) ifNil: [
			  self
				  problem: 'OpenSSL supports none of the ciphers that HTTP/2 needs'
				  unlessSucceeds: [ self ssl setCipherList: (self asCString: self ciphers) context: self address ] ]
]

{ #category : 'constants' }
H2TLSContext >> setMinimumProtocol [
	"SSL_CTRL_SET_MIN_PROTO_VERSION"

	^ 123
]

{ #category : 'accessing' }
H2TLSContext >> ssl [

	^ H2LibSSL uniqueInstance
]

{ #category : 'constants' }
H2TLSContext >> tls12 [

	^ 16r0303
]

{ #category : 'private' }
H2TLSContext >> useCertificatesOf: anH2TLSPem [

	| isFirst |
	isFirst := true.
	^ self crypto certificatesFrom: anH2TLSPem do: [ :certificate |
			  isFirst
				  ifTrue: [
						  isFirst := false.
						  self ssl useCertificate: certificate context: self address ]
				  ifFalse: [
						  self ssl
							  controlContext: self address
							  command: self addChainCertificate
							  number: 1
							  pointer: certificate ] ]
]

{ #category : 'constants' }
H2TLSContext >> verifyNone [

	^ 0
]

{ #category : 'constants' }
H2TLSContext >> verifyPeer [

	^ 1
]
