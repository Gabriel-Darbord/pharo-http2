"
I test that a server which runs takes a new certificate, and keeps the old one as long as the new one cannot be used.

The files of the server are server.pem and server.key in my directory. install: writes a certificate there, as a program that renews it does.

I come from grpc-pharo (GRPCServerCertificatesTest at de98faf).
"
Class {
	#name : 'H2ServerCertificatesTest',
	#superclass : 'H2SecureServerTestCase',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2ServerCertificatesTest >> assertShows: anH2TestCertificate [

	self assert: self shownFingerprint equals: (self fingerprintOf: anH2TestCertificate)
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> assertWillShow: anH2TestCertificate [

	| expected |
	expected := self fingerprintOf: anH2TestCertificate.
	self waitUntil: [ self shownFingerprint = expected ]
]

{ #category : 'accessing' }
H2ServerCertificatesTest >> chainFile [

	^ directory / 'server.pem'
]

{ #category : 'accessing' }
H2ServerCertificatesTest >> defaultTimeLimit [
	"New keys, handshakes and the clock of files take several seconds on a slow computer."

	^ 30 seconds
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> fingerprintOf: anH2TestCertificate [

	^ (H2OpenSSLLibrary critical: [ H2TLSCertificate at: anH2TestCertificate certificateAddress ]) fingerprint
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> install: anH2TestCertificate [

	self write: anH2TestCertificate file contents to: self chainFile.
	self write: anH2TestCertificate keyFile contents to: self keyFile
]

{ #category : 'accessing' }
H2ServerCertificatesTest >> keyFile [

	^ directory / 'server.key'
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> newCertificate [

	^ authority issueFor: 'DNS:localhost,IP:127.0.0.1'
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> openContexts [
	"How many contexts hold memory of OpenSSL, those of clients too."

	Smalltalk garbageCollect.
	^ H2OpenSSLHandle allInstances count: [ :each | each isFree not and: [ (each instVarNamed: #freeSelector) = #freeContext: ] ]
]

{ #category : 'running' }
H2ServerCertificatesTest >> setUp [

	super setUp.
	self install: certificate.
	server tlsSettings certificateFile: self chainFile keyFile: self keyFile.
	self startServer
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> shownFingerprint [
	"Of the certificate that a new connection gets."

	| transport |
	transport := self connectWith: [ :context |  ].
	^ [ transport peerCertificate fingerprint ] ensure: [ transport close ]
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testCertificateBeforeItsKey [
	"The two files are written one after the other. What stands between is never used, and reported once."

	| renewed |
	renewed := self newCertificate.
	self write: renewed file contents to: self chainFile.
	self waitUntil: [ certificateErrors isNotEmpty ].
	self assertShows: certificate.
	(Delay forMilliseconds: 2500) wait.
	self assert: certificateErrors size equals: 1.
	self assert: certificateErrors first class equals: H2TLSError.
	self write: renewed keyFile contents to: self keyFile.
	self assertWillShow: renewed.
	self assert: certificateErrors size equals: 1
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testHalfWrittenFile [

	| renewed text |
	renewed := self newCertificate.
	text := renewed file contents.
	self write: (text first: text size // 2) to: self chainFile.
	self should: [ server reloadCertificate ] raise: H2TLSError.
	self assertShows: certificate.
	self install: renewed.
	self assertWillShow: renewed
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testMissingFile [

	self keyFile delete.
	self waitUntil: [ certificateErrors isNotEmpty ].
	self assertServes.
	self assertShows: certificate.
	self install: certificate.
	server reloadCertificate.
	self assertServes
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testNewAuthorities [

	| caller other |
	other := H2TestCertificate authorityIn: directory.
	caller := other issueNamed: 'billing' extensions: #(  ).
	self write: authority file contents to: directory / 'clients.pem'.
	server tlsSettings requireClientCertificatesOf: directory / 'clients.pem'.
	server reloadCertificate.
	self write: other file contents to: directory / 'clients.pem'.
	server reloadCertificate.
	self
		assert: (self post: #[ 5 ] with: (self clientSettings
					  certificateFile: caller file keyFile: caller keyFile;
					  yourself))
		equals: #[ 5 ]
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testNewContextAfterADay [
	"It has a new key for the tickets of the clients."

	| certificates context |
	certificates := H2ServerCertificates settings: server tlsSettings.
	context := certificates context.
	3 timesRepeat: [ certificates look ].
	self assert: certificates context identicalTo: context.
	certificates instVarNamed: #openedAt put: Time millisecondClockValue - H2ServerCertificates maximumAge.
	certificates look.
	self deny: certificates context equals: context
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testNewFiles [
	"Nobody tells the server."

	| renewed |
	self assertShows: certificate.
	renewed := self newCertificate.
	self install: renewed.
	self assertWillShow: renewed.
	self assertEmpty: certificateErrors
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testNewKeyFromMemoryThatIsWrong [
	"The server says so, once, and keeps the certificate that it has."

	| renewed |
	renewed := self newCertificate.
	server tlsSettings
		certificatePem: renewed file contents
		keyPem: (renewed keyFileWithPassword: 'open sesame') contents
		password: 'open'.
	self assertShows: certificate.
	self should: [ server reloadCertificate ] raise: H2TLSError.
	self waitUntil: [ certificateErrors isNotEmpty ].
	self assert: (certificateErrors first messageText includesSubstring: 'its password is wrong').
	self assertShows: certificate.
	(Delay forMilliseconds: 1500) wait.
	self assert: certificateErrors size equals: 1
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testNewSettings [
	"What a message changes while the server runs counts for the next connection."

	server tlsSettings requireClientCertificatesOf: authority file.
	self should: [ self post: #[ 1 ] with: self clientSettings ] raise: H2Error.
	self assertHandshakeErrorIncludes: 'peer did not return a certificate'.
	server tlsSettings: self serverSettings.
	self assertServes.
	self assertShows: certificate
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testOldContextIsFreed [
	"A server that gets a new certificate every few weeks must not keep the old ones."

	| before |
	self assertServes.
	before := self openContexts.
	3 timesRepeat: [
			self install: self newCertificate.
			server reloadCertificate.
			self assertServes ].
	self waitUntil: [ self openContexts <= before ]
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testOpenConnectionGoesOn [

	| client renewed |
	client := H2Client to: 'https://localhost:' , server port printString.
	client tlsSettings: self clientSettings.
	[
		self assert: (client post: '/' contents: #[ 1 ]) contents equals: #[ 1 ].
		renewed := self newCertificate.
		self install: renewed.
		server reloadCertificate.
		self assertShows: renewed.
		self assert: (client post: '/' contents: #[ 2 ]) contents equals: #[ 2 ].
		self assert: client connection transport peerCertificate fingerprint equals: (self fingerprintOf: certificate) ] ensure: [
		client closeNow ]
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testReload [

	| renewed |
	renewed := self newCertificate.
	self install: renewed.
	server reloadCertificate.
	self assertShows: renewed
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testReloadWithoutTLS [

	{
		[ server stop ].
		[
			server tlsSettings: nil.
			self startServer ] } do: [ :each |
			each value.
			self
				should: [ server reloadCertificate ]
				raise: Error
				whoseDescriptionIncludes: 'does not run with TLS'
				description: 'It is stopped, or runs in the clear' ]
]

{ #category : 'tests' }
H2ServerCertificatesTest >> testStopEndsTheWatch [

	| watch |
	watch := server instVarNamed: #certificateWatch.
	self deny: watch isTerminated.
	server stop.
	self waitUntil: [ watch isTerminated ]
]

{ #category : 'helpers' }
H2ServerCertificatesTest >> write: aString to: aFileReference [
	"Windows does not number its files, and tells their time in seconds. A file that is replaced within a second by one of the same size cannot be told from it there, so I write it again. A renewal comes weeks later."

	| pem before |
	pem := H2TLSPem file: aFileReference.
	before := pem stamp.
	[
		aFileReference ensureDelete.
		aFileReference writeStreamDo: [ :out | out nextPutAll: aString ].
		pem stamp = before ] whileTrue: [ (Delay forMilliseconds: 100) wait ]
]
