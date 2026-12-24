"
I say which servers a client accepts over TLS, and which certificate it shows them. An H2Client has one of me.

	client := H2Client to: 'https://example.com'.
	client tlsSettings
		certificateAuthoritiesFile: 'ca.pem';
		certificateFile: 'client.pem' keyFile: 'client.key'

As I am created, I accept a server whose certificate comes from an authority that the system trusts, is valid today, and names the host of the URL. #certificateAuthoritiesFile: replaces the authorities of the system by those of a file. #serverName: gives the name to expect, when the server is reached by another one.

#acceptAnyServerCertificate turns the whole check off. Then anybody on the way to the server can read and change what is sent. It is for a test, and never needed for a server with a certificate of its own: give that certificate to #certificateAuthoritiesFile:.
"
Class {
	#name : 'H2ClientTLSSettings',
	#superclass : 'H2TLSSettings',
	#instVars : [
		'certificateAuthoritiesFile',
		'serverName',
		'acceptsAnyServerCertificate'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'server' }
H2ClientTLSSettings >> acceptAnyServerCertificate [
	"Turns off every check of the server. See the comment of the class."

	acceptsAnyServerCertificate := true.
	self forgetContext
]

{ #category : 'server' }
H2ClientTLSSettings >> acceptsAnyServerCertificate [

	^ acceptsAnyServerCertificate
]

{ #category : 'server' }
H2ClientTLSSettings >> certificateAuthoritiesFile [
	"Answers nil when the authorities of the system count."

	^ certificateAuthoritiesFile
]

{ #category : 'server' }
H2ClientTLSSettings >> certificateAuthoritiesFile: aFileReferenceOrString [
	"Only the certificates in this file are trusted: authorities, or the one of the server itself. nil goes back to the authorities of the system."

	certificateAuthoritiesFile := aFileReferenceOrString.
	self forgetContext
]

{ #category : 'private' }
H2ClientTLSSettings >> fileStamps [
	"The environment can name another directory."

	^ super fileStamps copyWith: (certificateAuthoritiesFile ifNil: [ H2SystemRoots directory ])
]

{ #category : 'private' }
H2ClientTLSSettings >> files [

	^ super files copyWith: (certificateAuthoritiesFile ifNil: [ H2SystemRoots file ])
]

{ #category : 'initialization' }
H2ClientTLSSettings >> initialize [

	super initialize.
	acceptsAnyServerCertificate := false
]

{ #category : 'private' }
H2ClientTLSSettings >> newContext: stamps [

	^ H2ClientTLSContext settings: self stamps: stamps
]

{ #category : 'server' }
H2ClientTLSSettings >> serverName [

	^ serverName
]

{ #category : 'server' }
H2ClientTLSSettings >> serverName: aStringOrNil [
	"The name that the certificate of the server must have, and that the server is told. nil means the host of the endpoint."

	serverName := aStringOrNil
]

{ #category : 'server' }
H2ClientTLSSettings >> serverNameFor: hostString [
	"Without the brackets of an IPv6 address, and without the dot that can end a full name: no certificate has them."

	^ ((serverName ifNil: [ hostString ]) trimBoth: [ :each | '[]' includes: each ]) trimRight: [ :each | each = $. ]
]
