"
I give a test a server with TLS that answers what it gets, and clients whose TLS the test can bend.

	testOldVersion
		self should: [ self connectWith: [ :context | context onlyVersion: 16r0302 ] ] raise: H2TLSError.
		self assertHandshakeErrorIncludes: 'unsupported protocol'

The texts of the handshakes that failed are in handshakeErrors. Each test also checks that the server leaves no session of OpenSSL behind.

I come from grpc-pharo (GRPCSecureServerTestCase at de98faf).
"
Class {
	#name : 'H2SecureServerTestCase',
	#superclass : 'H2TLSTestCase',
	#instVars : [
		'server',
		'transports',
		'handshakeErrors',
		'certificateErrors'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'testing' }
H2SecureServerTestCase class >> isAbstract [

	^ self == H2SecureServerTestCase
]

{ #category : 'helpers' }
H2SecureServerTestCase >> assertHandshakeErrorIncludes: aString [

	self waitUntil: [ handshakeErrors isNotEmpty ].
	self assert: (handshakeErrors first includesSubstring: aString) description: handshakeErrors first
]

{ #category : 'helpers' }
H2SecureServerTestCase >> assertServes [

	self assert: (self post: #[ 1 2 ] with: self clientSettings) equals: #[ 1 2 ]
]

{ #category : 'helpers' }
H2SecureServerTestCase >> connectSpeaking: aProtocolName with: aBlock [

	| transport |
	transport := H2TLSTransport
		             on: self newPeer
		             session:
		             ((H2TestClientTLSContext settings: self clientSettings with: aBlock)
			              newSessionFor: 'localhost'
			              speaking: aProtocolName).
	transports add: transport.
	transport handshakeWithin: 5.
	^ transport
]

{ #category : 'helpers' }
H2SecureServerTestCase >> connectWith: aBlock [
	"Answers the transport of a client whose H2TestClientTLSContext the block has changed."

	^ self connectSpeaking: 'h2' with: aBlock
]

{ #category : 'helpers' }
H2SecureServerTestCase >> get: aPath over: aTransport [
	"Speaks HTTP/1.1. Answers the contents."

	| channel out |
	channel := H2TransportChannel on: aTransport timeout: 5 deadline: nil.
	out := H2BodyWriteStream on: channel.
	(ZnRequest get: 'https://localhost' , aPath) writeOn: out.
	out flush.
	^ (ZnResponse readFrom: (H2BodyReadStream on: channel)) contents
]

{ #category : 'helpers' }
H2SecureServerTestCase >> getOverHTTP11With: anH2ClientTLSSettings [
	"On a connection of its own."

	| transport |
	transport := H2TLSTransport
		             on: self newPeer
		             session: (anH2ClientTLSSettings context newSessionFor: 'localhost' speaking: 'http/1.1').
	transports add: transport.
	transport handshakeWithin: 5.
	^ self get: '/' over: transport
]

{ #category : 'helpers' }
H2SecureServerTestCase >> newPeer [
	"The network below TLS, of a client that did not say anything yet."

	| transport |
	transport := H2SocketTransport connectTo: 'localhost' port: server port within: 5.
	transports add: transport.
	^ transport
]

{ #category : 'helpers' }
H2SecureServerTestCase >> openSessions [
	"Those of a server that still hold memory of OpenSSL."

	^ H2ServerTLSSession allInstances reject: [ :each | each isFree ]
]

{ #category : 'helpers' }
H2SecureServerTestCase >> post: aByteArray with: anH2ClientTLSSettings [
	"On a connection of its own. Answers what the server sends back."

	| client |
	client := H2Client to: 'https://localhost:' , server port printString.
	client tlsSettings: anH2ClientTLSSettings.
	^ [ (client post: '/' contents: aByteArray) contents ] ensure: [ client closeNow ]
]

{ #category : 'helpers' }
H2SecureServerTestCase >> readAllFrom: aTransport [
	"Until the server closes the connection."

	| buffer |
	buffer := ByteArray new: 1000.
	[ (aTransport receiveInto: buffer startingAt: 1) > 0 or: [ aTransport isOpen ] ] whileTrue: [ aTransport waitForInput: 100 ]
]

{ #category : 'helpers' }
H2SecureServerTestCase >> respondTo: aZnRequest [
	"For a test that wants another answer."

	^ ZnResponse ok: (aZnRequest entity ifNil: [ ZnEntity text: 'nothing' ])
]

{ #category : 'running' }
H2SecureServerTestCase >> setUp [

	super setUp.
	transports := OrderedCollection new.
	handshakeErrors := OrderedCollection new.
	certificateErrors := OrderedCollection new.
	server := H2Server on: 0.
	server
		bindingAddress: NetNameResolver loopBackAddress;
		tlsSettings: self serverSettings;
		onHandshakeError: [ :error :connection | handshakeErrors add: error messageText ];
		onCertificateError: [ :error | certificateErrors add: error ];
		onRequest: [ :request | self respondTo: request ]
]

{ #category : 'helpers' }
H2SecureServerTestCase >> startServer [

	server start.
	self waitUntil: [ server isRunning ]
]

{ #category : 'running' }
H2SecureServerTestCase >> tearDown [

	[
		transports ifNotNil: [ transports do: [ :each | each destroy ] ].
		server ifNotNil: [ server stopNow ].
		self waitUntil: [ self openSessions isEmpty ] ] ensure: [ super tearDown ]
]
