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
	problem ifNotNil: [ H2TLSError signal: problem ]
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

{ #category : 'private' }
H2TLSContext >> loadCertificate [

	settings certificateFile ifNil: [ ^ nil ].
	^ (self
		   problem: ('The certificate cannot be read from {1}' format: { settings certificateFile asString })
		   withFile: settings certificateFile
		   unlessSucceeds: [ self ssl useCertificateChainFile: (self asPath: settings certificateFile) context: self address ]) ifNil: [
			  self
				  problem: ('The key cannot be read from {1}, or does not belong to the certificate' format: { settings keyFile asString })
				  withFile: settings keyFile
				  unlessSucceeds: [ self usePrivateKey ] ]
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

{ #category : 'constants' }
H2TLSContext >> pemType [
	"SSL_FILETYPE_PEM"

	^ 1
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
H2TLSContext >> problem: aString withFile: aFileReferenceOrString unlessSucceeds: aBlock [
	"OpenSSL 3 gives no text when a file is missing."

	^ aFileReferenceOrString asFileReference exists
		  ifTrue: [ self problem: aString unlessSucceeds: aBlock ]
		  ifFalse: [ '{1}: the file does not exist' format: { aString } ]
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
H2TLSContext >> usePrivateKey [
	"OpenSSL reads the password from memory that does not move. Without a password there is an empty one, or OpenSSL would ask for it on the terminal."

	| memory bytes |
	bytes := self asCString: (settings keyPassword ifNil: [ '' ]).
	memory := ExternalAddress allocate: bytes size.
	^ [
		  bytes withIndexDo: [ :each :index | memory unsignedByteAt: index put: each ].
		  self ssl setPasswordData: memory context: self address.
		  self ssl usePrivateKeyFile: (self asPath: settings keyFile) type: self pemType context: self address ] ensure: [
			  self ssl setPasswordData: ExternalAddress null context: self address.
			  1 to: bytes size do: [ :index | memory unsignedByteAt: index put: 0 ].
			  memory free ]
]
