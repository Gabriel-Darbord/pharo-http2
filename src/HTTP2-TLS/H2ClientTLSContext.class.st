"
I am what the connections of a client share: also whom it trusts to sign the certificate of a server.

	context := H2ClientTLSSettings new context.
	session := context newSessionFor: 'example.com' speaking: 'h2'

- systemTrust: an H2SystemTrust when the system itself judges the certificates. nil when OpenSSL does it, with the authorities of a file or a directory.
"
Class {
	#name : 'H2ClientTLSContext',
	#superclass : 'H2TLSContext',
	#instVars : [
		'systemTrust'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'testing' }
H2ClientTLSContext >> isVerifying [
	"Whether the certificate of the server is checked."

	^ settings acceptsAnyServerCertificate not
]

{ #category : 'testing' }
H2ClientTLSContext >> isVerifyingWithOpenSSL [

	^ self isVerifying and: [ systemTrust isNil ]
]

{ #category : 'private' }
H2ClientTLSContext >> loadAuthorities [
	"Answers what is wrong, or nil."

	| problem |
	self isVerifying ifTrue: [
			problem := settings certificateAuthoritiesFile
				           ifNil: [ self loadSystemRoots ]
				           ifNotNil: [ :file | self loadAuthoritiesFile: file directory: nil ] ].
	self ssl
		setVerifyMode: (self isVerifyingWithOpenSSL
				 ifTrue: [ self verifyPeer ]
				 ifFalse: [ self verifyNone ])
		callback: ExternalAddress null
		context: self address.
	^ problem
]

{ #category : 'private' }
H2ClientTLSContext >> loadAuthoritiesFile: file directory: directory [

	| path |
	path := file ifNil: [ directory ].
	^ self
		  problem: ('The certificate authorities cannot be read from {1}' format: { path asString })
		  with: (H2TLSPem file: path)
		  unlessSucceeds: [ self ssl loadAuthoritiesFile: (self asPath: file) directory: (self asPath: directory) context: self address ]
]

{ #category : 'private' }
H2ClientTLSContext >> loadSystemRoots [

	| file directory |
	file := H2SystemRoots file.
	directory := H2SystemRoots directory.
	(file isNotNil or: [ directory isNotNil ]) ifTrue: [ ^ self loadAuthoritiesFile: file directory: directory ].
	systemTrust := H2SystemTrust current ifNil: [
			               OSPlatform current isWindows ifTrue: [ ^ self loadWindowsRoots ].
			               ^ self noRootsText ].
	^ nil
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

{ #category : 'accessing' }
H2ClientTLSContext >> systemTrust [
	"Who judges the certificate of the server, or nil when OpenSSL does it or nobody"

	^ systemTrust
]
