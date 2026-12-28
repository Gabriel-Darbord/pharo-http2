"
I test which servers a client accepts and what both sides learn when it does not, without a network. I come from grpc-pharo (GRPCHTTP2SecureStreamTest at de98faf).
"
Class {
	#name : 'H2TLSServerCheckTest',
	#superclass : 'H2TLSPairTestCase',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2TLSServerCheckTest >> assertConnectsTo: hostName [

	self assertConnectsTo: hostName with: self clientSettings
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> assertConnectsTo: hostName with: anH2ClientTLSSettings [
	"One byte array each way."

	self connectTo: hostName with: anH2ClientTLSSettings.
	self assert: (self send: #[ 1 2 3 ] from: server to: client) equals: #[ 1 2 3 ].
	self assert: (self send: #[ 4 5 ] from: client to: server) equals: #[ 4 5 ]
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> assertRefuses: hostName because: aString [

	self assertRefuses: hostName with: self clientSettings because: aString
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> assertRefuses: hostName with: anH2ClientTLSSettings because: aString [
	"The server never finishes the handshake, so nothing of a request can reach it."

	self
		should: [ self connectTo: hostName with: anH2ClientTLSSettings ]
		raise: H2Error
		withExceptionDo: [ :error |
		self assert: (error messageText includesSubstring: aString caseSensitive: false) description: error messageText ].
	self deny: server isEstablished
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> assertServerRefuses: serverText soThatTheClientReads: clientText [
	"With TLS 1.3 the client only learns it after its own handshake."

	self
		should: [ self connectTo: 'localhost' ]
		raise: H2TLSError
		whoseDescriptionIncludes: serverText
		description: 'The server says why'.
	self
		should: [
				self carryFrom: server to: client then: [
						client handshake.
						client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ] ]
		raise: H2TLSError
		whoseDescriptionIncludes: clientText
		description: 'The client learns it too'
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> connectTo: hostName [

	self connectTo: hostName with: self clientSettings
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> connectTo: hostName with: anH2ClientTLSSettings [

	self freeSessions.
	client := anH2ClientTLSSettings context newSessionFor: (anH2ClientTLSSettings serverNameFor: hostName) speaking: 'h2'.
	server := serverContext newSession.
	self finishHandshake
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> serveAnswering: aSymbol newestVersion: anInteger [

	serverContext := H2TestTLSContext settings: self serverSettings answering: aSymbol newestVersion: anInteger
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> serveNames: aString [

	self serveWith: (authority issueFor: aString)
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> serveWith: anH2TestCertificate [

	certificate := anH2TestCertificate.
	serverContext := self serverSettings context
]

{ #category : 'helpers' }
H2TLSServerCheckTest >> settingsForAnotherAuthority [

	^ H2ClientTLSSettings new
		  certificateAuthoritiesFile: (H2TestCertificate authorityIn: directory) file;
		  yourself
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsANameThatEndsWithADot [

	self assertConnectsTo: 'localhost.'
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsAWildcard [

	self serveNames: 'DNS:*.example.com'.
	self assertConnectsTo: 'a.example.com'
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsAnAddress [

	self assertConnectsTo: '127.0.0.1'
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsAnAddressOfVersion6 [

	self serveNames: 'IP:::1'.
	self assertConnectsTo: '[::1]'
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsAnyServerCertificateWhenAsked [

	self serveWith: (authority issueFor: 'DNS:example.com' from: -2 days to: -1 day).
	self assertConnectsTo: 'localhost' with: (H2ClientTLSSettings new
			 acceptAnyServerCertificate;
			 yourself)
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsTheCertificateOfTheServerAsTheTrustedOne [

	self assertConnectsTo: 'localhost' with: (H2ClientTLSSettings new
			 certificateAuthoritiesFile: certificate file;
			 yourself)
]

{ #category : 'tests - accepted' }
H2TLSServerCheckTest >> testAcceptsTheNameInTheSettings [

	self serveNames: 'DNS:other.example.com'.
	self assertConnectsTo: 'localhost' with: (self clientSettings
			 serverName: 'other.example.com';
			 yourself)
]

{ #category : 'tests - told' }
H2TLSServerCheckTest >> testKnowsTheCertificateOfTheServer [

	self connectTo: 'localhost'.
	self assert: client peerCertificate dnsNames equals: #( 'localhost' ).
	self assert: client peerCertificate ipAddresses equals: { #[ 127 0 0 1 ] }.
	self assert: server peerCertificate isNil
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesACertificateNotYetValid [

	self serveWith: (authority issueFor: 'DNS:localhost' from: 1 hour to: 2 days).
	self assertRefuses: 'localhost' because: 'certificate is not yet valid'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAServerThatRefusesHTTP2 [
	"The server ends the handshake, and the client reads its alert."

	self serveAnswering: #refused newestVersion: 16r0304.
	self should: [ self connectTo: 'localhost' ] raise: H2TLSError.
	self
		should: [ self carryFrom: server to: client then: [ client handshake ] ]
		raise: H2NotSupported
		whoseDescriptionIncludes: 'does not speak HTTP/2'
		description: 'The client says what is missing'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAServerWithoutHTTP2 [

	self serveAnswering: #none newestVersion: 16r0304.
	{
		self clientSettings.
		(H2ClientTLSSettings new
			 acceptAnyServerCertificate;
			 yourself) } do: [ :each | self assertRefuses: 'localhost' with: each because: 'does not speak HTTP/2' ]
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAWildcardForAPartOfAName [

	self serveNames: 'DNS:a*.example.com'.
	self assertRefuses: 'ab.example.com' because: 'hostname mismatch'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAWildcardOneLevelTooHigh [

	self serveNames: 'DNS:*.example.com'.
	self assertRefuses: 'a.b.example.com' because: 'hostname mismatch'.
	self assertRefuses: 'example.com' because: 'hostname mismatch'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnAddressThatTheCertificateDoesNotHave [

	self assertRefuses: '127.0.0.2' because: 'IP address mismatch'.
	self assertRefuses: '[::1]' because: 'IP address mismatch'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnAddressWrittenAsAName [

	self serveNames: 'DNS:127.0.0.1'.
	self assertRefuses: '127.0.0.1' because: 'IP address mismatch'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnEmptyName [
	"There would be nothing to compare the certificate with."

	#( '' '.' '[]' ) do: [ :each |
			self
				should: [ self connectTo: each ]
				raise: H2TLSError
				whoseDescriptionIncludes: 'has no name'
				description: 'No certificate has it' ]
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnExpiredCertificate [

	self serveWith: (authority issueFor: 'DNS:localhost' from: -2 days to: -1 hour).
	self assertRefuses: 'localhost' because: 'certificate has expired'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnOldProtocol [

	self serveAnswering: #chosen newestVersion: 16r0302.
	self should: [ self connectTo: 'localhost' ] raise: H2TLSError.
	self
		should: [ self carryFrom: server to: client then: [ client handshake ] ]
		raise: H2TLSError
		whoseDescriptionIncludes: 'protocol version'
		description: 'TLS 1.1 is too old'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnUnknownAuthority [

	self assertRefuses: 'localhost' with: self settingsForAnotherAuthority because: 'no trusted authority has signed it'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testRefusesAnotherName [

	self assertRefuses: 'example.com' because: 'hostname mismatch'
]

{ #category : 'tests - versions' }
H2TLSServerCheckTest >> testSpeaksEachVersion [

	{
		(16r0303 -> 'TLSv1.2').
		(16r0304 -> 'TLSv1.3') } do: [ :each |
			self serveAnswering: #chosen newestVersion: each key.
			self assertConnectsTo: 'localhost'.
			self assert: client version equals: each value ]
]

{ #category : 'tests - told' }
H2TLSServerCheckTest >> testTellsNoNameForAnAddress [

	self serveAnswering: #chosen newestVersion: 16r0304.
	self connectTo: '127.0.0.1'.
	self assert: server clientSaysServerName isNil
]

{ #category : 'tests - certificate of the client' }
H2TLSServerCheckTest >> testTellsThatTheServerWantsACertificate [

	serverContext := (self serverSettings
		                  requireClientCertificatesOf: authority file;
		                  yourself) context.
	self assertServerRefuses: 'peer did not return a certificate' soThatTheClientReads: 'certificate required'
]

{ #category : 'tests - certificate of the client' }
H2TLSServerCheckTest >> testTellsThatTheServerWantsACertificateWithTLS12 [

	serverContext := H2TestTLSContext
		                 settings: (self serverSettings
				                  requireClientCertificatesOf: authority file;
				                  yourself)
		                 answering: #chosen
		                 newestVersion: 16r0303.
	self assertServerRefuses: 'peer did not return a certificate' soThatTheClientReads: 'handshake failure'
]

{ #category : 'tests - told' }
H2TLSServerCheckTest >> testTellsTheServerItsName [

	self serveAnswering: #chosen newestVersion: 16r0304.
	self connectTo: 'localhost'.
	self assert: server clientSaysServerName equals: 'localhost'
]

{ #category : 'tests - refused' }
H2TLSServerCheckTest >> testTellsTheServerWhyItIsRefused [

	self assertRefuses: 'localhost' with: self settingsForAnotherAuthority because: 'certificate'.
	self
		should: [ self carryFrom: client to: server then: [ server handshake ] ]
		raise: H2TLSError
		whoseDescriptionIncludes: 'unknown ca'
		description: 'The client sends an alert'
]
