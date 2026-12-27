"
I test the TLS of one connection without a network: I carry the bytes between the two sides myself, in pieces of a size that I choose.
"
Class {
	#name : 'H2TLSPairTestCase',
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

{ #category : 'testing' }
H2TLSPairTestCase class >> isAbstract [

	^ self == H2TLSPairTestCase
]

{ #category : 'helpers' }
H2TLSPairTestCase >> carryFrom: aSession to: anotherSession then: aBlock [
	"The block runs after each piece."

	| piece count |
	piece := ByteArray new: pieceSize.
	[ (count := aSession takeOutputInto: piece) > 0 ] whileTrue: [
			anotherSession receive: piece count: count.
			aBlock value ]
]

{ #category : 'helpers' }
H2TLSPairTestCase >> finishHandshake [

	[ client handshake & server handshake ] whileFalse: [
			self carryFrom: client to: server then: [ server handshake ].
			self carryFrom: server to: client then: [ client handshake ] ]
]

{ #category : 'helpers' }
H2TLSPairTestCase >> freeSessions [

	client ifNotNil: [ client free ].
	server ifNotNil: [ server free ]
]

{ #category : 'helpers' }
H2TLSPairTestCase >> newSessions [

	client := clientContext newSessionFor: 'localhost' speaking: 'h2'.
	server := serverContext newSession
]

{ #category : 'helpers' }
H2TLSPairTestCase >> send: aByteArray from: aSession to: anotherSession [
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
H2TLSPairTestCase >> setUp [

	super setUp.
	pieceSize := 1000.
	clientContext := self clientSettings context.
	serverContext := self serverSettings context.
	self newSessions
]

{ #category : 'running' }
H2TLSPairTestCase >> tearDown [

	self freeSessions.
	super tearDown
]

{ #category : 'helpers' }
H2TLSPairTestCase >> updateKeysOf: aSession [
	"The next data has new keys, and asks the other side to change its own."

	aSession whileOpen: [ :address | H2TestLibSSL uniqueInstance updateKeys: address type: 1 ]
]
