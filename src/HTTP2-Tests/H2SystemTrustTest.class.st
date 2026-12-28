"
I test that a client lets the system judge the certificate of a server, and obeys it. Most of my tests ask an H2TestSystemTrust, so they run everywhere. Those about the real system are skipped on Linux, which does not judge.
"
Class {
	#name : 'H2SystemTrustTest',
	#superclass : 'H2TLSPairTestCase',
	#instVars : [
		'trust'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2SystemTrustTest >> assertRefuses: aBlock because: aString [
	"The versions of OpenSSL do not write their reasons with the same capitals."

	self
		should: aBlock
		raise: H2TLSError
		withExceptionDo: [ :error |
		self assert: (error messageText includesSubstring: aString caseSensitive: false) description: error messageText ]
]

{ #category : 'helpers' }
H2SystemTrustTest >> connectTo: hostName answering: aBlock [
	"The block says what the system answers."

	trust := H2TestSystemTrust answering: aBlock.
	self freeSessions.
	client := (H2TestClientTLSContext settings: H2ClientTLSSettings new with: [ :new | new systemTrust: trust ])
		          newSessionFor: hostName
		          speaking: 'h2'.
	server := serverContext newSession.
	self finishHandshake
]

{ #category : 'helpers' }
H2SystemTrustTest >> environment: aString is: aValue during: aBlock [

	| environment before |
	environment := OSEnvironment current.
	before := environment at: aString ifAbsent: [ nil ].
	environment at: aString put: aValue.
	^ aBlock ensure: [ before ifNil: [ environment removeKey: aString ] ifNotNil: [ environment at: aString put: before ] ]
]

{ #category : 'tests' }
H2SystemTrustTest >> testAsksWithTheWholeChain [

	| intermediate chain |
	intermediate := authority issueAuthority.
	certificate := intermediate issueFor: 'DNS:localhost'.
	chain := certificate fileWith: { intermediate }.
	serverContext := (H2ServerTLSSettings new
		                  certificateFile: chain keyFile: certificate keyFile;
		                  yourself) context.
	self connectTo: 'localhost' answering: [ nil ].
	self assert: (self send: #[ 1 2 3 ] from: client to: server) equals: #[ 1 2 3 ].
	self assert: trust serverName equals: 'localhost'.
	self assert: trust certificates size equals: 2.
	self assert: trust certificates first equals: client peerCertificate bytes
]

{ #category : 'tests' }
H2SystemTrustTest >> testCarriesNoDataWhenTheCheckIsCutOff [
	"As a deadline of the program does it"

	| release process |
	release := Semaphore new.
	process := [
		           self connectTo: 'localhost' answering: [
				           release wait.
				           nil ] ] fork.
	[ trust isNotNil and: [ trust serverName isNotNil ] ] whileFalse: [ 10 milliSeconds wait ].
	process terminate.
	release signal.
	self assertRefuses: [ client encrypt: #[ 1 ] from: 1 count: 1 ] because: 'was not checked'
]

{ #category : 'tests' }
H2SystemTrustTest >> testChecksTheNameItself [
	"With the same rules on all systems"

	#( 'example.com' 'hostname mismatch' '127.0.0.2' 'IP address mismatch' ) pairsDo: [ :name :reason |
			self assertRefuses: [ self connectTo: name answering: [ nil ] ] because: reason.
			self assert: trust serverName isNil ].
	self connectTo: '127.0.0.1' answering: [ nil ].
	self assert: client isEstablished
]

{ #category : 'tests' }
H2SystemTrustTest >> testDoesNotWaitLongerThanItMay [

	| release |
	release := Semaphore new.
	trust := H2TestSystemTrust answering: [
			         release wait.
			         nil ].
	self assert: (trust refusalOf: #(  ) from: 'localhost' within: 0.05) equals: 'the system has not answered within 0.05 s'.
	release signal
]

{ #category : 'tests' }
H2SystemTrustTest >> testEndsAQuestionWhenTheImageIsStartedAgain [
	"The thread that was asked does not exist any more."

	| answer done |
	done := Semaphore new.
	trust := H2TestSystemTrust answering: [ Semaphore new wait ].
	[
		answer := trust refusalOf: #(  ) from: 'localhost' within: 5.
		done signal ] fork.
	[ trust serverName isNil ] whileTrue: [ 10 milliSeconds wait ].
	H2SystemTrust startUp: true.
	self deny: (done waitTimeoutSeconds: 4).
	self assert: (answer includesSubstring: H2TLSError imageRestarted messageText)
]

{ #category : 'tests' }
H2SystemTrustTest >> testIsNotAskedWhenTheAuthoritiesAreGiven [

	self assert: self clientSettings context systemTrust isNil.
	self assert: (H2ClientTLSSettings new
			 acceptAnyServerCertificate;
			 yourself) context systemTrust isNil
]

{ #category : 'tests' }
H2SystemTrustTest >> testIsNotAskedWhenTheEnvironmentNamesTheAuthorities [
	"The same settings take the change."

	| settings before |
	settings := H2ClientTLSSettings new.
	before := settings context systemTrust.
	self environment: 'SSL_CERT_FILE' is: authority file fullName during: [ self assert: settings context systemTrust isNil ].
	self environment: 'SSL_CERT_DIR' is: directory fullName during: [ self assert: settings context systemTrust isNil ].
	self assert: settings context systemTrust identicalTo: before
]

{ #category : 'tests' }
H2SystemTrustTest >> testRefusesWhatTheSystemRefuses [
	"Also when the program tries to go on."

	self
		assertRefuses: [ self connectTo: 'localhost' answering: [ 'it is distrusted' ] ]
		because: 'refused for localhost: it is distrusted'.
	self deny: client isEstablished.
	self assertRefuses: [ client handshake ] because: 'it is distrusted'.
	self assertRefuses: [ client encrypt: #[ 1 ] from: 1 count: 1 ] because: 'it is distrusted'
]

{ #category : 'tests' }
H2SystemTrustTest >> testServerDoesNotFinishWhenItIsRefused [
	"Else it would wait for the requests of a client that has left."

	self assertRefuses: [ self connectTo: 'localhost' answering: [ 'it is distrusted' ] ] because: 'it is distrusted'.
	self assert: client outputSize equals: 0.
	self deny: server handshake
]

{ #category : 'tests - system' }
H2SystemTrustTest >> testSystemRefusesAnUnknownAuthority [

	H2SystemTrust current ifNil: [ ^ self skip: 'This system does not judge certificates' ].
	self
		assertRefuses: [
				self freeSessions.
				client := H2ClientTLSSettings new context newSessionFor: 'localhost' speaking: 'h2'.
				server := serverContext newSession.
				self finishHandshake ]
		because: 'refused for localhost: no trusted authority has signed it'
]

{ #category : 'tests - system' }
H2SystemTrustTest >> testSystemRefusesWhatIsNoCertificate [

	H2SystemTrust current ifNil: [ ^ self skip: 'This system does not judge certificates' ].
	{
		#(  ).
		{ #[ 1 2 3 ] } } do: [ :each | self assert: (H2SystemTrust current refusalOf: each from: 'localhost' within: 10) isString ]
]

{ #category : 'tests' }
H2SystemTrustTest >> testTrustsNobodyWhenTheSystemFails [

	self assertRefuses: [ self connectTo: 'localhost' answering: [ Error signal: 'no such function' ] ] because: 'no such function'
]
