"
I test which certificates of clients a server takes, and what a handler reads in them. What each handler has read is in callers.

I come from grpc-pharo (GRPCServerClientCertificateTest at de98faf).
"
Class {
	#name : 'H2ServerClientCertificateTest',
	#superclass : 'H2SecureServerTestCase',
	#instVars : [
		'callers'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2ServerClientCertificateTest >> ask [

	server tlsSettings askForClientCertificatesOf: authority file.
	self startServer
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> assertRefuses: anH2TestCertificate because: aString [

	self should: [ self callAs: anH2TestCertificate ] raise: H2Error.
	self assertHandshakeErrorIncludes: aString.
	self assertEmpty: callers
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> call [
	"Without a certificate."

	self post: #[ 1 ] with: self clientSettings
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> callAs: anH2TestCertificate [
	"Answers what the handler has read."

	self post: #[ 1 ] with: (self clientSettings
			 certificateFile: anH2TestCertificate file keyFile: anH2TestCertificate keyFile;
			 yourself).
	^ callers last
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> clientNamed: aString extensions: associations [

	^ authority issueNamed: aString extensions: associations
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> clientOfAnotherAuthority [

	^ (H2TestCertificate authorityIn: directory) issueNamed: 'billing' extensions: #(  )
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> require [

	server tlsSettings requireClientCertificatesOf: authority file.
	self startServer
]

{ #category : 'helpers' }
H2ServerClientCertificateTest >> respondTo: aZnRequest [

	callers add: H2CurrentStream value clientCertificate.
	^ super respondTo: aZnRequest
]

{ #category : 'running' }
H2ServerClientCertificateTest >> setUp [

	super setUp.
	callers := OrderedCollection new
]

{ #category : 'tests - identity' }
H2ServerClientCertificateTest >> testAlternativeNames [

	| caller |
	self require.
	caller := self callAs: (self clientNamed: 'billing' extensions: { (H2TestCertificate namesExtension:
				            'DNS:billing.example.com,URI:spiffe://example.com/billing,email:billing@example.com,IP:10.1.2.3,IP:::1,DNS:other.example.com,RID:1.2.3') }).
	self assert: caller dnsNames equals: #( 'billing.example.com' 'other.example.com' ).
	self assert: caller uris equals: #( 'spiffe://example.com/billing' ).
	self assert: caller emailAddresses equals: #( 'billing@example.com' ).
	self assert: caller ipAddresses equals: {
			#[ 10 1 2 3 ].
			#[ 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1 ] }.
	self assert: caller alternativeNames size equals: 6.
	self assert: caller alternativeNames second equals: #uri -> 'spiffe://example.com/billing'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testAsked [

	self ask.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) subject equals: 'CN=billing'.
	self call.
	self assert: callers last isNil
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testAskedRefusesABadOne [
	"Showing none is allowed, showing a wrong one is not."

	self ask.
	self assertRefuses: self clientOfAnotherAuthority because: 'certificate'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testExpired [

	self require.
	self assertRefuses: (authority issueFor: 'DNS:billing.example.com' from: -2 days to: -1 day) because: 'certificate has expired'
]

{ #category : 'tests - identity' }
H2ServerClientCertificateTest >> testFingerprint [

	| caller client pem |
	self require.
	client := self clientNamed: 'billing' extensions: #(  ).
	caller := self callAs: client.
	pem := client file contents lines reject: [ :each | each beginsWith: '-----' ].
	self assert: caller bytes equals: (String empty join: pem) base64Decoded.
	self assert: caller fingerprint equals: (SHA256 hashMessage: caller bytes) hex
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testInTheClear [

	| client |
	server tlsSettings: nil.
	self startServer.
	client := H2Client to: 'http://localhost:' , server port printString.
	[ client get: '/' ] ensure: [ client closeNow ].
	self assert: callers size equals: 1.
	self assert: callers first isNil
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testMadeForServersOnly [

	self require.
	self
		assertRefuses: (self clientNamed: 'billing' extensions: { H2TestCertificate serverOnlyExtension })
		because: 'certificate purpose'
]

{ #category : 'tests - identity' }
H2ServerClientCertificateTest >> testNoAlternativeNames [

	| caller |
	self require.
	caller := self callAs: (self clientNamed: 'billing' extensions: #(  )).
	self assertEmpty: caller alternativeNames.
	self assertEmpty: caller dnsNames
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testNoneWhenRequired [

	self require.
	self should: [ self call ] raise: H2Error.
	self assertHandshakeErrorIncludes: 'peer did not return a certificate'.
	self assertEmpty: callers
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testNotAsked [
	"The client has one, and nobody asks for it."

	self startServer.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) isNil
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testNotYetValid [

	self require.
	self
		assertRefuses: (authority issueFor: 'DNS:billing.example.com' from: 1 day to: 2 days)
		because: 'certificate is not yet valid'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testOneConnectionShowsOneCertificate [
	"Clients beside each other are not mixed up."

	| billing |
	self require.
	billing := self clientNamed: 'billing' extensions: #(  ).
	self callAs: billing.
	self callAs: (self clientNamed: 'shipping' extensions: #(  )).
	self callAs: billing.
	self assert: (callers collect: [ :each | each subject ] as: Array) equals: #( 'CN=billing' 'CN=shipping' 'CN=billing' )
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testOtherAuthority [

	self require.
	self assertRefuses: self clientOfAnotherAuthority because: 'unable to get local issuer certificate'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testOverHTTP11 [
	"The handler reads the same, whatever the client speaks."

	| client transport |
	self require.
	self should: [ self getOverHTTP11With: self clientSettings ] raise: H2Error.
	self assertEmpty: callers.
	client := self clientNamed: 'billing' extensions: #(  ).
	self getOverHTTP11With: (self clientSettings
			 certificateFile: client file keyFile: client keyFile;
			 yourself).
	self assert: callers last subject equals: 'CN=billing'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testRequired [

	self require.
	self
		assert: (self callAs: (self clientNamed: 'billing' extensions: { H2TestCertificate clientOnlyExtension })) subject
		equals: 'CN=billing'
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testRequiredFromMemory [

	server tlsSettings requireClientCertificatesOfPem: authority file contents.
	self startServer.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) subject equals: 'CN=billing'.
	self should: [ self call ] raise: H2Error
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testRequiredInEachVersion [
	"With TLS 1.2 the client learns it in the handshake, with TLS 1.3 after it."

	self require.
	#( 16r0303 16r0304 ) do: [ :version |
			handshakeErrors removeAll.
			self should: [ self readAllFrom: (self connectWith: [ :context | context onlyVersion: version ]) ] raise: H2TLSError.
			self assertHandshakeErrorIncludes: 'peer did not return a certificate' ]
]

{ #category : 'tests' }
H2ServerClientCertificateTest >> testSelfSigned [

	self require.
	self assertRefuses: (H2TestCertificate authorityIn: directory) because: 'self'
]

{ #category : 'tests - identity' }
H2ServerClientCertificateTest >> testSubject [
	"What could be taken for another part of the name is escaped, and so is every character outside ASCII."

	self require.
	self assert: (self callAs: (self clientNamed: 'a,O=Bank' extensions: #(  ))) subject equals: 'CN=a\,O=Bank'.
	self
		assert: (self callAs: (self clientNamed: 'Caf' , (Character value: 233) asString extensions: #(  ))) subject
		equals: 'CN=Caf\C3\A9'
]

{ #category : 'tests - identity' }
H2ServerClientCertificateTest >> testZeroInName [
	"A name that is cut at its zero would pass for another one."

	| der name |
	self require.
	name := 'good.example' , Character null asString , '.evil.example'.
	der := #[ 16r82 ] , { name size } asByteArray , name asByteArray.
	der := #[ 16r30 ] , { der size } asByteArray , der.
	self
		assert:
		(self callAs: (self clientNamed: 'billing' extensions: { (H2TestCertificate namesExtension: 'DER:' , der hex) })) dnsNames
		equals: { name }
]
