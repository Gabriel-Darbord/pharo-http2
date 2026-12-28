"
I test the messages of the sessions of TLS, and that the other side cannot hold one without end. Some of my tests come from grpc-pharo (GRPCTLSSessionTest at de98faf).
"
Class {
	#name : 'H2TLSSessionTest',
	#superclass : 'H2TLSPairTestCase',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2TLSSessionTest >> serveOffering: names to: anH2ServerTLSSettings [
	"The client takes HTTP/1.1."

	self freeSessions.
	serverContext := anH2ServerTLSSettings context.
	client := (H2TestClientTLSContext settings: self clientSettings with: [ :new | new offeredProtocols: names ])
		          newSessionFor: 'localhost'
		          speaking: 'http/1.1'.
	server := serverContext newSession.
	self finishHandshake
]

{ #category : 'tests' }
H2TLSSessionTest >> testBytesCanComeInPiecesOfEverySize [
	"From the handshake on, with a change of keys in the middle."

	| message |
	message := (1 to: 700) collect: [ :each | each \\ 256 ] as: ByteArray.
	#( 1 2 3 5 7 16 17 100 299 5000 ) do: [ :size |
			self freeSessions.
			pieceSize := size.
			self newSessions.
			self finishHandshake.
			self assert: (self send: message from: server to: client) equals: message.
			self updateKeysOf: server.
			self assert: (self send: message from: server to: client) equals: message.
			self assert: (self send: message from: client to: server) equals: message ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testCannotBeUsedOnceFree [

	self finishHandshake.
	client
		free;
		free.
	self assert: client isFree.
	self should: [ client encrypt: #[ 1 ] from: 1 count: 1 ] raise: H2TransportError.
	self should: [ client decryptInto: (ByteArray new: 1) startingAt: 1 count: 1 ] raise: H2TransportError
]

{ #category : 'tests' }
H2TLSSessionTest >> testChoosesHTTP2AmongOthers [
	"As curl and the browsers ask."

	| offer |
	offer := 'http/1.1' asByteArray.
	offer := #[ 8 ] , offer , #[ 2 104 50 ].
	{
		(offer -> 10).
		(#[ 2 104 50 ] , offer -> 1).
		(#[ 2 104 51 ] , (offer first: 9) -> 0).
		(#[ 3 104 50 99 ] -> 0).
		(#[ 4 2 104 50 9 ] -> 0).
		(#[ 200 104 50 ] -> 0).
		(#[  ] -> 0) } do: [ :each | self assert: (H2ServerTLSContext positionOf: 'h2' in: each key) equals: each value ].
	self assert: (H2ServerTLSContext positionOf: 'http/1.1' in: #[ 2 104 51 ] , offer) equals: 4
]

{ #category : 'tests' }
H2TLSSessionTest >> testDataInBuffersThatItFills [
	"Each buffer is as large as the record, or a part of it, so nothing tells that the record was read to its end. Such data is still data."

	self finishHandshake.
	#( 100 200 250 ) do: [ :size |
			| data |
			data := ByteArray new: size withAll: 7.
			H2TLSRecordCount maximumWithoutData + 10 timesRepeat: [ self assert: (self send: data from: client to: server) equals: data ] ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testHTTP11WhenTheServerAcceptsIt [

	#( #( 'http/1.1' ) #( 'http/1.0' 'http/1.1' ) #(  ) ) do: [ :names |
			self serveOffering: names to: (self serverSettings
					 acceptHTTP11;
					 yourself).
			self assert: server isEstablished.
			self assert: server applicationProtocol equals: (names ifNotEmpty: [ 'http/1.1' ] ifEmpty: [ nil ]) ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testProtocolAndVersion [

	self finishHandshake.
	self assert: client applicationProtocol equals: 'h2'.
	self assert: server applicationProtocol equals: 'h2'.
	self assert: client version equals: 'TLSv1.3'.
	self assert: server version equals: 'TLSv1.3'
]

{ #category : 'tests' }
H2TLSSessionTest >> testRefusesBytesThatWereChanged [
	"The error stays the same from then on."

	| piece count |
	self finishHandshake.
	self send: #[ 1 ] from: server to: client.
	server encrypt: #[ 1 2 3 ] from: 1 count: 3.
	piece := ByteArray new: 1000.
	count := server takeOutputInto: piece.
	piece at: count put: ((piece at: count) bitXor: 1).
	client receive: piece count: count.
	2 timesRepeat: [
			self
				should: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ]
				raise: H2TLSError
				whoseDescriptionIncludes: 'bad record mac'
				description: 'The error says what is wrong' ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testRefusesChangesOfKeysWithoutEnd [
	"Data between them does not help. The error stays the same from then on."

	self finishHandshake.
	self
		should: [
				200 timesRepeat: [
						self updateKeysOf: server.
						self send: #[ 1 ] from: server to: client ] ]
		raise: H2TLSError
		whoseDescriptionIncludes: 'too many messages'
		description: 'Each change of keys costs time'.
	self should: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ] raise: H2TLSError
]

{ #category : 'tests' }
H2TLSSessionTest >> testRefusesHTTP11 [
	"A server that serves nothing but HTTP/2 does not have to say so."

	#( #( 'http/1.1' ) #(  ) ) do: [ :names |
			self
				should: [ self serveOffering: names to: self serverSettings ]
				raise: H2TLSError
				whoseDescriptionIncludes: 'does not ask for HTTP/2'
				description: 'It says what is missing'.
			self deny: server isEstablished ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testTakesChangesOfKeysNowAndThen [

	self finishHandshake.
	50 timesRepeat: [
			self updateKeysOf: server.
			self assert: (self send: #[ 1 2 3 ] from: server to: client) equals: #[ 1 2 3 ] ]
]

{ #category : 'tests' }
H2TLSSessionTest >> testTellsAnEnd [

	self finishHandshake.
	self deny: client hasEnded.
	server end.
	self carryFrom: server to: client then: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ].
	self assert: client hasEnded
]

{ #category : 'tests' }
H2TLSSessionTest >> testTerminatedWhileOpenSSLAsks [
	"OpenSSL is half way through a function when it asks for the protocol. The process that waits for the handshake goes, and frees the session. OpenSSL must finish first."

	| accepting ended wasFreeInside |
	ended := Semaphore new.
	serverContext := H2TestTLSContext
		                 settings: self serverSettings
		                 answeringWith: [
				                 [ accepting terminate ] forkAt: Processor activePriority + 1.
				                 (Delay forMilliseconds: 50) wait.
				                 wasFreeInside := server isFree.
				                 2 ]
		                 newestVersion: 16r0304.
	self freeSessions.
	self newSessions.
	client handshake.
	accepting := [
		             [ self carryFrom: client to: server then: [ server handshake ] ] ensure: [
				             server free.
				             ended signal ] ] newProcess.
	accepting resume.
	self deny: (ended waitTimeoutSeconds: 5).
	self assert: server isFree.
	self deny: wasFreeInside
]
