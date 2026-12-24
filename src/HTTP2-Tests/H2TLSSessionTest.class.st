"
I test the TLS of one connection without a network: I carry the bytes between the two sides myself, in pieces of a size that I choose.
"
Class {
	#name : 'H2TLSSessionTest',
	#superclass : 'H2TLSTestCase',
	#instVars : [
		'clientContext',
		'serverContext',
		'client',
		'server',
		'pieceSize'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2TLSSessionTest >> carryFrom: aSession to: anotherSession then: aBlock [
	"The block runs after each piece."

	| piece count |
	piece := ByteArray new: pieceSize.
	[ (count := aSession takeOutputInto: piece) > 0 ] whileTrue: [
			anotherSession receive: piece count: count.
			aBlock value ]
]

{ #category : 'helpers' }
H2TLSSessionTest >> finishHandshake [

	[ client handshake & server handshake ] whileFalse: [
			self carryFrom: client to: server then: [ server handshake ].
			self carryFrom: server to: client then: [ client handshake ] ]
]

{ #category : 'helpers' }
H2TLSSessionTest >> freeSessions [

	client ifNotNil: [ client free ].
	server ifNotNil: [ server free ]
]

{ #category : 'helpers' }
H2TLSSessionTest >> newSessions [

	client := clientContext newSessionFor: 'localhost' speaking: 'h2'.
	server := serverContext newSession
]

{ #category : 'helpers' }
H2TLSSessionTest >> send: aByteArray from: aSession to: anotherSession [
	"Answers what arrives."

	| buffer |
	buffer := ByteArray new: 100.
	aSession encrypt: aByteArray from: 1 count: aByteArray size.
	^ ByteArray streamContents: [ :output |
			  self carryFrom: aSession to: anotherSession then: [
					  | count |
					  [ (count := anotherSession decryptInto: buffer startingAt: 1 count: buffer size) > 0 ] whileTrue: [
						  output next: count putAll: buffer startingAt: 1 ] ] ]
]

{ #category : 'running' }
H2TLSSessionTest >> setUp [

	super setUp.
	pieceSize := 1000.
	clientContext := self clientSettings context.
	serverContext := self serverSettings context.
	self newSessions
]

{ #category : 'running' }
H2TLSSessionTest >> tearDown [

	self freeSessions.
	super tearDown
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
	self assert: (serverContext positionOfProtocolIn: offer) equals: 10.
	self assert: (serverContext positionOfProtocolIn: #[ 2 104 50 ] , offer) equals: 1.
	self assert: (serverContext positionOfProtocolIn: #[ 3 104 50 99 ]) equals: 0.
	self assert: (serverContext positionOfProtocolIn: #[ 4 2 104 50 9 ]) equals: 0.
	self assert: (serverContext positionOfProtocolIn: #[ 200 104 50 ]) equals: 0.
	self assert: (serverContext positionOfProtocolIn: #[  ]) equals: 0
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
H2TLSSessionTest >> testTellsAnEnd [

	self finishHandshake.
	self deny: client hasEnded.
	server end.
	self carryFrom: server to: client then: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ].
	self assert: client hasEnded
]

{ #category : 'helpers' }
H2TLSSessionTest >> updateKeysOf: aSession [
	"The next data has new keys, and asks the other side to change its own."

	aSession whileOpen: [ :address | H2TestLibSSL uniqueInstance updateKeys: address type: 1 ]
]
