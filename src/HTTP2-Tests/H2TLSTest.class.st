"
I test a client and a server that speak TLS over sockets of this machine.
"
Class {
	#name : 'H2TLSTest',
	#superclass : 'H2TLSTestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2TLSTest >> assertRefusedBecause: aString [

	self
		should: [ client get: '/' ]
		raise: H2Error
		whoseDescriptionIncludes: aString
		description: 'The connection is refused with a reason'
]

{ #category : 'helpers' }
H2TLSTest >> newClient [

	^ (H2Client to: 'https://localhost:' , server port printString)
		  tlsSettings: self clientSettings;
		  yourself
]

{ #category : 'helpers' }
H2TLSTest >> newPeer [
	"The network below TLS, of a client that did not say anything yet."

	^ H2SocketTransport connectTo: 'localhost' port: server port within: 5
]

{ #category : 'helpers' }
H2TLSTest >> serveWith: aServerTLSSettings [

	server ifNotNil: [ server stopNow ].
	server := H2Server on: 0.
	server
		bindingAddress: NetNameResolver loopBackAddress;
		tlsSettings: aServerTLSSettings;
		onRequest: [ :request | ZnResponse ok: (request entity ifNil: [ ZnEntity text: request uri pathPrintString ]) ];
		start.
	self waitUntil: [ server isRunning ].
	client := self newClient
]

{ #category : 'running' }
H2TLSTest >> setUp [

	super setUp.
	self serveWith: self serverSettings
]

{ #category : 'running' }
H2TLSTest >> tearDown [

	client ifNotNil: [
			client closeNow.
			client connection ifNotNil: [ :connection | connection waitUntilOver: 3000 ] ].
	server stopNow.
	super tearDown
]

{ #category : 'tests' }
H2TLSTest >> testARenewedCertificateServesNewConnections [

	| new |
	self assert: (client get: '/') isSuccess.
	new := authority issueFor: 'DNS:example.com'.
	server tlsSettings certificateFile: new file keyFile: new keyFile.
	self assert: (client get: '/') isSuccess.
	client := self newClient.
	self assertRefusedBecause: 'mismatch'
]

{ #category : 'tests' }
H2TLSTest >> testAcceptsAnyCertificateWhenAsked [

	client tlsSettings: (H2ClientTLSSettings new
			 acceptAnyServerCertificate;
			 yourself).
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests' }
H2TLSTest >> testGet [

	self assert: (client get: '/hello') contents equals: '/hello'.
	self assert: client connection transport isSecure.
	self assert: client connection transport description equals: 'TLSv1.3'.
	self assert: server localUrl scheme equals: #https
]

{ #category : 'tests' }
H2TLSTest >> testLargeBodies [

	| bytes |
	bytes := (1 to: 1000000) collect: [ :each | each * 7 \\ 256 ] as: ByteArray.
	self assert: (client post: '/' contents: bytes) contents equals: bytes
]

{ #category : 'tests' }
H2TLSTest >> testManyRequestsAtOnce [

	| exchanges |
	exchanges := (1 to: 200) collect: [ :each | client getAsync: '/' , each printString ].
	exchanges doWithIndex: [ :each :index | self assert: each value contents equals: '/' , index printString ].
	self assert: server connections size equals: 1
]

{ #category : 'tests' }
H2TLSTest >> testRefusesAnExpiredCertificate [

	certificate := authority issueFor: 'DNS:localhost' from: -2 days to: -1 day.
	self serveWith: self serverSettings.
	self assertRefusedBecause: 'expired'
]

{ #category : 'tests' }
H2TLSTest >> testRefusesAnUnknownAuthority [

	client tlsSettings: H2ClientTLSSettings new.
	self assertRefusedBecause: 'certificate'
]

{ #category : 'tests' }
H2TLSTest >> testRefusesAnotherName [

	self serveWith: (H2ServerTLSSettings new
			 certificateFile: (certificate := authority issueFor: 'DNS:example.com') file keyFile: certificate keyFile;
			 yourself).
	self assertRefusedBecause: 'mismatch'.
	client := self newClient.
	client tlsSettings serverName: 'example.com'.
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests' }
H2TLSTest >> testServerEndsASlowHandshake [
	"And it holds nobody meanwhile."

	| peer |
	server limits handshakeSeconds: 1.
	peer := self newPeer.
	[
		peer send: #[ 22 3 1 ] count: 3 within: 1.
		self assert: (client get: '/') isSuccess.
		self waitUntil: [ server connections size = 1 ] ] ensure: [ peer close ].
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests' }
H2TLSTest >> testServerNeedsItsCertificateToStart [

	server stopNow.
	client := nil.
	server tlsSettings: (H2ServerTLSSettings new
			 certificateFile: directory / 'none.pem' keyFile: nil;
			 yourself).
	self should: [ server start ] raise: H2TLSError.
	self deny: server isRunning
]

{ #category : 'tests' }
H2TLSTest >> testServerRefusesAClientWithoutHTTP2 [

	| transport |
	transport := H2TLSTransport
		             on: self newPeer
		             session: (self clientSettings context newSessionFor: 'localhost' speaking: 'http/1.1').
	[ self should: [ transport handshakeWithin: 5 ] raise: H2Error ] ensure: [ transport close ].
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests' }
H2TLSTest >> testServerSurvivesGarbage [

	| random |
	random := Random seed: 42.
	1 to: 50 do: [ :size |
			| peer bytes |
			peer := self newPeer.
			bytes := (1 to: size * 10) collect: [ :each | random nextInteger: 255 ] as: ByteArray.
			[ peer send: bytes count: bytes size within: 1 ]
				on: H2TransportError
				do: [ :error | error return ].
			peer destroy ].
	self waitUntil: [ server connections isEmpty ].
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests' }
H2TLSTest >> testTellsThatTheConnectionWasCut [

	| exchange started |
	started := Semaphore new.
	server onRequest: [ :request |
			started signal.
			(Delay forSeconds: 5) wait ].
	exchange := client postAsync: '/' contents: 'x'.
	started waitTimeoutSeconds: 5.
	server stopNow.
	self should: [ exchange value ] raise: H2Error
]

{ #category : 'tests' }
H2TLSTest >> testZincLogEvents [
	"Zinc logs a connection from its beginning to its end, unless one turns that off. Its events are made to be printed."

	| texts |
	texts := OrderedCollection new.
	ZnLogEvent announcer when: ZnServerLogEvent do: [ :event | texts add: event printString ] for: self.
	[
		client get: '/'.
		client close.
		self waitUntil: [ texts anySatisfy: [ :text | text endsWith: 'Connection Closed 127.0.0.1' ] ] ] ensure: [
		ZnLogEvent announcer unsubscribe: self ].
	#( 'Connection Accepted 127.0.0.1' 'Request Read' 'Response Written' 'GET /' ) do: [ :each |
		self assert: (texts anySatisfy: [ :text | text includesSubstring: each ]) ]
]

{ #category : 'helpers' }
H2TLSTest >> waitUntil: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 5000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	self assert: aBlock value
]
