"
I test the TLS of a server: its certificate, what it refuses, and handshakes that go wrong or never end. I come from grpc-pharo (GRPCSecureServerTest at de98faf).
"
Class {
	#name : 'H2SecureServerTest',
	#superclass : 'H2SecureServerTestCase',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2SecureServerTest >> assertServesWith: aBlock [
	"The block gets new settings."

	server isRunning ifTrue: [ server stop ].
	server tlsSettings: (self settingsWith: aBlock).
	self startServer.
	self assertServes
]

{ #category : 'helpers' }
H2SecureServerTest >> assertStartFailsBecause: aString with: aBlock [
	"The block gets new settings."

	server tlsSettings: (self settingsWith: aBlock).
	self
		should: [ server start ]
		raise: H2TLSError
		withExceptionDo: [ :error | self assert: (error messageText includesSubstring: aString) description: error messageText ].
	self deny: server isRunning
]

{ #category : 'helpers' }
H2SecureServerTest >> clientHello [
	"What a client says first."

	| bytes count session |
	session := self clientSettings context newSessionFor: 'localhost' speaking: 'h2'.
	session handshake.
	bytes := ByteArray new: 4096.
	count := session takeOutputInto: bytes.
	session free.
	^ bytes first: count
]

{ #category : 'accessing' }
H2SecureServerTest >> defaultTimeLimit [
	"Many handshakes take several seconds on a slow computer."

	^ 60 seconds
]

{ #category : 'helpers' }
H2SecureServerTest >> denyReachable: aString from: anObject [
	"Follows the instance variables and elements of what belongs to this library."

	| seen toVisit |
	seen := IdentitySet new.
	toVisit := OrderedCollection with: anObject.
	[ toVisit isEmpty ] whileFalse: [
			| each |
			each := toVisit removeLast.
			(each isString or: [ each isKindOf: ByteArray ]) ifTrue: [ self deny: (each asByteArray asString includesSubstring: aString) ].
			((each class name beginsWith: 'H2') or: [ each isArray ]) ifTrue: [
					1 to: each class instSize + each basicSize do: [ :index |
							| value |
							value := index <= each class instSize
								         ifTrue: [ each instVarAt: index ]
								         ifFalse: [ each basicAt: index - each class instSize ].
							(seen includes: value) ifFalse: [
									seen add: value.
									toVisit add: value ] ] ] ]
]

{ #category : 'helpers' }
H2SecureServerTest >> logOf: aBlock [
	"What Pharo writes to PharoDebug.log when nobody handles the error of the block."

	| log |
	self
		should: aBlock
		raise: H2TLSError
		withExceptionDo: [ :error | log := String streamContents: [ :out | error signalerContext errorReportOn: out ] ].
	^ log
]

{ #category : 'helpers' }
H2SecureServerTest >> send: aByteArray [
	"On a connection of its own, which it answers."

	| peer |
	peer := self newPeer.
	peer send: aByteArray count: aByteArray size within: 5.
	^ peer
]

{ #category : 'helpers' }
H2SecureServerTest >> settingsWith: aBlock [

	| settings |
	settings := H2ServerTLSSettings new.
	aBlock value: settings.
	^ settings
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testCertificateAndKeyInOneText [
	"The settings keep the certificates of the text, and not the key."

	| both settings |
	both := certificate keyFile contents , certificate file contents , certificate keyFile contents , authority file contents.
	settings := self settingsWith: [ :new |
			            new
				            certificatePem: both keyPem: both;
				            requireClientCertificatesOfPem: both ].
	self denyReachable: 'PRIVATE KEY' from: settings.
	self denyReachable: certificate keyFile contents lines second from: settings.
	settings askForNoClientCertificate.
	server tlsSettings: settings.
	self startServer.
	self denyReachable: 'PRIVATE KEY' from: server.
	self assertServes
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testCertificateBetweenServerAndAuthority [
	"The client knows the first authority only."

	| intermediate |
	intermediate := authority issueAuthority.
	certificate := intermediate issueFor: 'DNS:localhost'.
	self assertServesWith: [ :settings |
		settings certificateFile: (certificate fileWith: { intermediate }) keyFile: certificate keyFile ].
	self assertServesWith: [ :settings |
		settings certificatePem: (certificate fileWith: { intermediate }) contents keyPem: certificate keyFile contents ]
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testCertificateFromMemory [

	self assertServesWith: [ :settings |
		settings certificatePem: certificate file contents keyPem: certificate keyFile contents asByteArray ]
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testCertificateThatIsMissing [

	self
		assertStartFailsBecause: 'none.pem: the file does not exist'
		with: [ :settings | settings certificateFile: directory / 'none.pem' keyFile: certificate keyFile ].
	self
		assertStartFailsBecause: 'none.key'
		with: [ :settings | settings certificateFile: certificate file keyFile: directory / 'none.key' ].
	self assertStartFailsBecause: 'needs a certificate' with: [ :settings |  ]
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testChangesOfKeysThatNobodyReads [
	"The server answers each change with one of its own, which must not fill its memory. The network can take all of them before it knows that the server has left."

	| transport |
	self startServer.
	transport := self connectWith: [ :context | context onlyVersion: 16r0304 ].
	self waitUntil: [ server connections size = 1 ].
	200000 timesRepeat: [ transport session updateKeys ].
	[ transport sendAllWithin: 5 ]
		on: H2TransportError
		do: [ :error | error return ].
	self waitUntil: [ server connections isEmpty ].
	self assertServes
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testChangesOfKeysWithoutEnd [
	"The client waits for each answer, so nothing fills up. Each change costs the server some work and carries no data."

	| buffer transport |
	self startServer.
	buffer := ByteArray new: 65536.
	transport := self connectWith: [ :context | context onlyVersion: 16r0304 ].
	self
		should: [
				1000 timesRepeat: [
						transport session updateKeys.
						transport sendAllWithin: 5.
						transport waitForInput: 1000.
						transport transport receiveInto: buffer startingAt: 1 ] ]
		raise: H2TransportError.
	self waitUntil: [ server connections isEmpty ].
	self assertServes
]

{ #category : 'tests' }
H2SecureServerTest >> testChoosesAmongProtocols [

	| transport |
	self startServer.
	transport := self connectWith: [ :context | context offeredProtocols: #( 'http/1.1' 'h3' 'h2' ) ].
	self assert: transport session applicationProtocol equals: 'h2'
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testClientInTheClear [

	| client |
	self startServer.
	client := H2Client to: 'http://localhost:' , server port printString.
	[ self should: [ client get: '/' ] raise: H2Error ] ensure: [ client closeNow ].
	self assertHandshakeErrorIncludes: 'The TLS handshake failed'.
	self waitUntil: [ server connections isEmpty ].
	self assertServes
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testClientThatLeavesDuringTheHandshake [

	self startServer.
	self newPeer close.
	(self send: self clientHello) close.
	self waitUntil: [ handshakeErrors size = 2 ].
	self waitUntil: [ server connections isEmpty ].
	self assertServes
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testDamagedCertificateFromMemory [
	"The key that follows a certificate without an end is not kept with it."

	| damaged |
	damaged := (certificate file contents lines allButLast copyWith: '') joinUsing: String lf.
	self assertStartFailsBecause: 'The certificate cannot be read from memory' with: [ :settings |
			settings certificatePem: damaged , certificate keyFile contents keyPem: certificate keyFile contents.
			self denyReachable: 'PRIVATE KEY' from: settings ].
	self
		assertStartFailsBecause: 'The certificate cannot be read from memory'
		with: [ :settings | settings certificatePem: certificate keyFile contents keyPem: certificate keyFile contents ]
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testErrorInTheBlockForHandshakes [
	"It is a mistake of the user, and only the connection that failed anyway knows it."

	server onHandshakeError: [ :error |
			handshakeErrors add: error messageText.
			self error: 'A mistake in the block' ].
	self startServer.
	2 timesRepeat: [ self newPeer close ].
	self waitUntil: [ handshakeErrors size = 2 ].
	self waitUntil: [ server connections isEmpty ].
	self assertServes
]

{ #category : 'tests' }
H2SecureServerTest >> testHTTP11 [
	"A client that asks for it, and one that does not say what it speaks, as an old one does not."

	server onRequest: [ :request |
		ZnResponse ok: (ZnEntity text: H2CurrentStream value request scheme , request uri pathPrintString) ].
	self startServer.
	#( #( 'http/1.1' ) #( 'http/1.0' 'http/1.1' ) #(  ) ) do: [ :names |
			| transport |
			transport := self connectSpeaking: 'http/1.1' with: [ :context | context offeredProtocols: names ].
			self assert: transport applicationProtocol equals: (names ifNotEmpty: [ 'http/1.1' ] ifEmpty: [ nil ]).
			#( '/a' '/b' ) do: [ :path | self assert: (self get: path over: transport) equals: 'https' , path ] ].
	self assertEmpty: handshakeErrors
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testHandshakeOfRubbish [
	"Random bytes, some of them in a record that looks right."

	| random |
	self startServer.
	random := Random seed: 50.
	50 timesRepeat: [
			| bytes |
			bytes := ByteArray new: 1 + (random nextInteger: 600).
			1 to: bytes size do: [ :index | bytes at: index put: (random nextInteger: 256) - 1 ].
			bytes size odd ifTrue: [ bytes := #[ 22 3 1 ] , (bytes size asByteArrayOfSize: 2) , bytes ].
			(self send: bytes) close ].
	self assertServes.
	self waitUntil: [ server connections isEmpty ].
	self assert: handshakeErrors size equals: 50
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testHandshakeThatNeverEnds [

	server limits handshakeSeconds: 1.
	self startServer.
	10 timesRepeat: [ self send: #[ 22 ] ].
	self waitUntil: [ server connections size = 10 ].
	self assertServes.
	self waitUntil: [ server connections isEmpty ].
	self assert: handshakeErrors size equals: 10
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testKeyOfAnotherCertificate [

	self
		assertStartFailsBecause: 'does not belong to the certificate'
		with: [ :settings | settings certificateFile: certificate file keyFile: authority keyFile ]
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testKeyWithPassword [

	| keyFile |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	self assertServesWith: [ :settings | settings certificateFile: certificate file keyFile: keyFile password: 'open sesame' ].
	self assertServesWith: [ :settings |
		settings certificateFile: certificate file keyFile: keyFile secret: (H2TLSSecret from: 'open sesame') ].
	self assertServesWith: [ :settings |
		settings certificatePem: certificate file contents keyPem: keyFile contents password: 'open sesame' ]
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testLogHasNoSecret [
	"The log has the variables of each method on the stack. In Pharo 12 and 13 it has the source of each block too, so the password is not in one."

	| keyFile settings log |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	settings := H2ServerTLSSettings new.
	settings certificatePem: certificate file contents keyPem: keyFile contents password: 'abracadabra'.
	log := self logOf: [
			       server tlsSettings: settings.
			       server start ].
	self assert: (log includesSubstring: 'H2Server>>start').
	self deny: (log includesSubstring: 'abracadabra').
	self deny: (log includesSubstring: 'PRIVATE KEY').
	settings certificateFile: certificate file keyFile: keyFile secret: (H2TLSSecret from: 'abracadabra').
	log := self logOf: [
			       server tlsSettings: settings.
			       server start ].
	self deny: (log includesSubstring: 'abracadabra')
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testNewVersionWhileTheServerRuns [
	"OpenSSL knows the callback by its address, and a running server goes on using it. So it has to live on, with the block of the version that is loaded."

	| callback |
	self startServer.
	callback := H2ServerTLSContext protocolCallback.
	callback instVarNamed: #block put: [ :ssl :chosen :chosenSize :offered :offeredSize :argument | 2 ].
	H2ServerTLSContext initialize.
	self assert: H2ServerTLSContext protocolCallback identicalTo: callback.
	self connectSpeaking: 'http/1.1' with: [ :context | context offeredProtocols: #( 'http/1.1' ) ].
	self assertServes
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testOldVersion [

	self startServer.
	self should: [ self connectWith: [ :context | context onlyVersion: 16r0302 ] ] raise: H2TLSError.
	self assertHandshakeErrorIncludes: 'unsupported protocol'.
	self assertServes
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testOtherProtocol [

	self startServer.
	self should: [ self connectWith: [ :context | context offeredProtocols: #( 'http/1.0' 'h2c' 'h' ) ] ] raise: H2NotSupported.
	self assertHandshakeErrorIncludes: 'ALPN'.
	self assertServes
]

{ #category : 'tests' }
H2SecureServerTest >> testSecurityLevel [
	"The keys of the test have 128 bits of security, and no level above 3 takes them."

	server tlsSettings securityLevel: 2.
	self startServer.
	self assertServes.
	server stop.
	self assertStartFailsBecause: 'too small' with: [ :settings |
			settings
				certificateFile: certificate file keyFile: certificate keyFile;
				securityLevel: 5 ]
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testServerNameThatDoesNotMatch [
	"The client refuses. The server learns it from the alert."

	certificate := authority issueFor: 'DNS:other.example'.
	server tlsSettings: self serverSettings.
	self startServer.
	self should: [ self assertServes ] raise: H2TLSError.
	self assertHandshakeErrorIncludes: 'bad certificate'
]

{ #category : 'tests' }
H2SecureServerTest >> testServesInEachVersion [

	self startServer.
	{
		(16r0303 -> 'TLSv1.2').
		(16r0304 -> 'TLSv1.3') } do: [ :each |
			| transport |
			transport := self connectWith: [ :context | context onlyVersion: each key ].
			self assert: transport description equals: each value.
			self assert: transport session applicationProtocol equals: 'h2' ].
	self assertEmpty: handshakeErrors
]

{ #category : 'tests' }
H2SecureServerTest >> testSettingsOfAnOlderVersion [
	"A saved image can have settings, and a server with them, from before HTTP/1.1. They have nil for what is new."

	| settings |
	settings := server tlsSettings.
	settings instVarNamed: #acceptsHTTP11 put: nil.
	self deny: settings acceptsHTTP11.
	self startServer.
	self connectSpeaking: 'http/1.1' with: [ :context | context offeredProtocols: #( 'http/1.1' ) ].
	server stop.
	settings instVarNamed: #acceptsHTTP11 put: nil.
	server tlsSettings: settings.
	self startServer.
	self connectSpeaking: 'http/1.1' with: [ :context | context offeredProtocols: #( 'http/1.1' ) ].
	self assertServes
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testShowsNoSecret [
	"Neither the password nor the key is in an object of the image that I can reach."

	| keyLine keyFile settings |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	keyLine := certificate keyFile contents lines second.
	settings := self settingsWith: [ :new | new certificatePem: certificate file contents keyPem: certificate keyFile contents ].
	self denyReachable: keyLine from: settings.
	settings := self settingsWith: [ :new |
		            new certificateFile: certificate file keyFile: keyFile secret: (H2TLSSecret from: 'open sesame') ].
	self denyReachable: 'open sesame' from: settings.
	server tlsSettings: settings.
	self startServer.
	self denyReachable: 'open sesame' from: server
]

{ #category : 'tests' }
H2SecureServerTest >> testStopDoesNotWaitForAHandshake [

	self startServer.
	self send: #[ 22 ].
	self waitUntil: [ server connections size = 1 ].
	self assertServes.
	self assert: [ server stop ] timeToRun < 5 seconds.
	self assertEmpty: server connections
]

{ #category : 'tests - attacks' }
H2SecureServerTest >> testStopDuringHandshakes [
	"A handshake that is stopped in the middle, while OpenSSL asks the image to choose a protocol, must leave nothing behind."

	| hello random |
	hello := self clientHello.
	random := Random seed: 7.
	20 timesRepeat: [
			self startServer.
			10 timesRepeat: [ self send: hello ].
			(Delay forMilliseconds: (random nextInteger: 15)) wait.
			server stopNow.
			self waitUntil: [ self openSessions isEmpty ] ].
	self startServer.
	self assertServes
]

{ #category : 'tests - certificate' }
H2SecureServerTest >> testWrongPassword [

	| keyFile |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	self
		assertStartFailsBecause: 'The key cannot be read from'
		with: [ :settings | settings certificateFile: certificate file keyFile: keyFile password: 'open' ].
	self
		assertStartFailsBecause: 'this is no key in PEM, or its password is wrong'
		with: [ :settings | settings certificatePem: certificate file contents keyPem: keyFile contents password: 'open' ].
	self
		assertStartFailsBecause: 'its password is not a text'
		with: [ :settings | settings certificateFile: certificate file keyFile: keyFile password: 1234 ]
]

{ #category : 'tests - refused' }
H2SecureServerTest >> testWrongPreface [
	"In the handshake the client has said that it speaks HTTP/2."

	| peer |
	self startServer.
	peer := H2RawPeer on: (self connectWith: [ :context |  ]).
	peer sendBytes: 'GET / HTTP/1.1' asByteArray.
	self assert: (peer next: H2GoAwayFrame) code equals: H2ErrorCode protocolError.
	self assert: peer waitForEnd
]
