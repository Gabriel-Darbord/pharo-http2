"
I say which certificate a server shows, and which ones it asks of its clients. An H2Server with TLS has one of me.

	settings := H2ServerTLSSettings new
		            certificateFile: 'server.pem' keyFile: 'server.key' password: 'secret';
		            requireClientCertificatesOf: 'authorities-of-clients.pem';
		            yourself.
	server := (H2Server on: 8443)
		          tlsSettings: settings;
		          yourself

Without a message about clients, none is asked for a certificate. With requireClientCertificatesOf: a client without a good one cannot connect. With askForClientCertificatesOf: it can, and a handler decides what it may do.

When the files have changed but cannot be used, for example because only one of the two is new yet, I go on with what I had read before.

- clientAuthorities: who signs the certificates of the clients, an H2TLSPem;
- clientVerification: #none, #asked or #required;
- securityLevel: how strong keys and signatures must be, nil for what OpenSSL was built with;
- acceptsHTTP11: whether the handshake lets a client in that does not speak HTTP/2. An H2Server turns it on.
"
Class {
	#name : 'H2ServerTLSSettings',
	#superclass : 'H2TLSSettings',
	#instVars : [
		'clientAuthorities',
		'clientVerification',
		'securityLevel',
		'acceptsHTTP11'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'accessing' }
H2ServerTLSSettings >> acceptHTTP11 [
	"For a server that serves a client without HTTP/2 too"

	self acceptsHTTP11 ifTrue: [ ^ self ].
	acceptsHTTP11 := true.
	self forgetContext
]

{ #category : 'testing' }
H2ServerTLSSettings >> acceptsHTTP11 [
	"Settings in an image from before this was known have nil."

	^ acceptsHTTP11 ifNil: [ false ]
]

{ #category : 'clients' }
H2ServerTLSSettings >> askForClientCertificatesOf: aFileReferenceOrString [
	"A client can show a certificate of the authorities in this file, or none at all. What handles the request decides then."

	self verifyClients: #asked with: (H2TLSPem file: aFileReferenceOrString)
]

{ #category : 'clients' }
H2ServerTLSSettings >> askForClientCertificatesOfPem: aStringOrByteArray [
	"As #askForClientCertificatesOf:, with the text of the authorities."

	self verifyClients: #asked with: (H2TLSPem bytes: aStringOrByteArray)
]

{ #category : 'clients' }
H2ServerTLSSettings >> askForNoClientCertificate [

	self verifyClients: #none with: nil
]

{ #category : 'clients' }
H2ServerTLSSettings >> asksForClientCertificate [

	^ clientVerification ~= #none
]

{ #category : 'clients' }
H2ServerTLSSettings >> clientAuthorities [
	"An H2TLSPem, or nil when no client is asked."

	^ clientAuthorities
]

{ #category : 'accessing' }
H2ServerTLSSettings >> context [
	"The files of a certificate are not renewed in one step, and the clients must not notice it."

	| before |
	before := context.
	^ [ super context ]
		  on: H2TLSError
		  do: [ :error |
				  (before isNil or: [ before isFree ]) ifTrue: [ error pass ].
				  before ]
]

{ #category : 'private' }
H2ServerTLSSettings >> fileStamps [

	^ super fileStamps copyWith: (clientAuthorities ifNotNil: [ clientAuthorities stamp ])
]

{ #category : 'initialization' }
H2ServerTLSSettings >> initialize [

	super initialize.
	clientVerification := #none
]

{ #category : 'private' }
H2ServerTLSSettings >> newContext: stamps [

	certificate ifNil: [ H2TLSError signal: 'A server needs a certificate' ].
	^ H2ServerTLSContext settings: self stamps: stamps
]

{ #category : 'clients' }
H2ServerTLSSettings >> requireClientCertificatesOf: aFileReferenceOrString [
	"Only a client with a certificate of the authorities in this file can connect."

	self verifyClients: #required with: (H2TLSPem file: aFileReferenceOrString)
]

{ #category : 'clients' }
H2ServerTLSSettings >> requireClientCertificatesOfPem: aStringOrByteArray [
	"As #requireClientCertificatesOf:, with the text of the authorities."

	self verifyClients: #required with: (H2TLSPem bytes: aStringOrByteArray)
]

{ #category : 'clients' }
H2ServerTLSSettings >> requiresClientCertificate [

	^ clientVerification = #required
]

{ #category : 'accessing' }
H2ServerTLSSettings >> securityLevel [
	"nil means the one that OpenSSL was built with."

	^ securityLevel
]

{ #category : 'accessing' }
H2ServerTLSSettings >> securityLevel: anIntegerOrNil [
	"How strong the keys and the signatures of both sides must be, from 0 to 5 (SSL_CTX_set_security_level of OpenSSL). With 2 they have 112 bits of security or more: RSA has at least 2048 bits, and SHA-1 signs nothing."

	securityLevel := anIntegerOrNil.
	self forgetContext
]

{ #category : 'private' }
H2ServerTLSSettings >> verifyClients: aSymbol with: anH2TLSPemOrNil [

	clientAuthorities := anH2TLSPemOrNil.
	clientVerification := aSymbol.
	self forgetContext
]
