"
I am what the connections of a client share: also the certificate authorities that it trusts.

	context := H2ClientTLSSettings new context.
	session := context newSessionFor: 'example.com' speaking: 'h2'
"
Class {
	#name : 'H2ClientTLSContext',
	#superclass : 'H2TLSContext',
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'testing' }
H2ClientTLSContext >> isVerifying [
	"Whether the certificate of the server is checked."

	^ settings acceptsAnyServerCertificate not
]

{ #category : 'private' }
H2ClientTLSContext >> loadAuthorities [

	self ssl
		setVerifyMode: (self isVerifying
				 ifTrue: [ self verifyPeer ]
				 ifFalse: [ self verifyNone ])
		callback: ExternalAddress null
		context: self address.
	self isVerifying ifFalse: [ ^ nil ].
	^ settings certificateAuthoritiesFile
		  ifNil: [ self loadSystemRoots ]
		  ifNotNil: [ :file | self loadAuthoritiesFile: file directory: nil ]
]

{ #category : 'private' }
H2ClientTLSContext >> loadAuthoritiesFile: file directory: directory [

	| path |
	path := file ifNil: [ directory ].
	^ self
		  problem: ('The certificate authorities cannot be read from {1}' format: { path asString })
		  withFile: path
		  unlessSucceeds: [ self ssl loadAuthoritiesFile: (self asPath: file) directory: (self asPath: directory) context: self address ]
]

{ #category : 'private' }
H2ClientTLSContext >> loadSystemRoots [

	| file directory |
	file := H2SystemRoots file.
	directory := H2SystemRoots directory.
	(file isNotNil or: [ directory isNotNil ]) ifTrue: [ ^ self loadAuthoritiesFile: file directory: directory ].
	OSPlatform current isWindows ifTrue: [ ^ self loadWindowsRoots ].
	^ self noRootsText
]

{ #category : 'private' }
H2ClientTLSContext >> loadWindowsRoots [
	"One that OpenSSL cannot read is skipped."

	| store count |
	store := self ssl certificateStoreOfContext: self address.
	count := 0.
	H2WindowsCertificateStore uniqueInstance rootsDo: [ :pointerHolder :size |
			| certificate |
			certificate := self crypto certificateFrom: pointerHolder size: size.
			certificate isNull ifFalse: [
					count := count + (self crypto addCertificate: certificate toStore: store).
					self crypto freeCertificate: certificate ] ].
	^ count = 0 ifTrue: [ self noRootsText ]
]

{ #category : 'private' }
H2ClientTLSContext >> method [

	^ self ssl clientMethod
]

{ #category : 'sessions' }
H2ClientTLSContext >> newSessionFor: serverName speaking: aProtocolName [
	"serverName is the one that the certificate must have. The protocol is named as in ALPN: h2 or http/1.1."

	^ H2ClientTLSSession context: self serverName: serverName protocol: aProtocolName
]

{ #category : 'private' }
H2ClientTLSContext >> noRootsText [

	^ 'No certificate authorities of the system were found, so no server can be checked. Give a file with certificateAuthoritiesFile:'
]

{ #category : 'private' }
H2ClientTLSContext >> prepareSide [

	^ self loadAuthorities
]

{ #category : 'constants' }
H2ClientTLSContext >> verifyNone [

	^ 0
]

{ #category : 'constants' }
H2ClientTLSContext >> verifyPeer [

	^ 1
]
