"
I carry the bytes of a connection over TLS.

	H2TLSTransport connectTo: 'example.com' port: 443 settings: H2ClientTLSSettings new speaking: 'h2' within: 10

An H2TLSSession does the TLS and never waits. I move the bytes between it and an H2SocketTransport. This is how one process reads from me while another one writes:

- Each of the two only holds the session while it computes. Both wait for the network without it.
- What the session has to say leaves in the order in which it was made, so one process at a time sends it. The one that writes waits until all of it has left.
- The one that reads can also have something to send, for TLS answers some messages of the other side. It sends what the socket takes at once, and never waits. When another process is sending, that one looks again before it stops, and takes this with it.

HTTP/2 says itself when a message is complete. So I do not tell a connection that was cut from one that ended well.

- isInputLeft: whether the network had something when I last looked;
- incoming, outgoing: buffers, small until something large comes or goes;
- outgoing: encrypted bytes that still have to leave, from outgoingStart to outgoingEnd.
"
Class {
	#name : 'H2TLSTransport',
	#superclass : 'H2Transport',
	#instVars : [
		'transport',
		'session',
		'version',
		'sending',
		'incoming',
		'isInputLeft',
		'outgoing',
		'outgoingStart',
		'outgoingEnd'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSTransport class >> connectTo: hostName port: port settings: anH2ClientTLSSettings speaking: aProtocolName within: seconds [
	"The protocol is named as in ALPN: h2 or http/1.1. Signals H2NotSupported when the server does not speak it, and H2TransportError when something else goes wrong. H2TLSError is a kind of that."

	| session new |
	session := anH2ClientTLSSettings context newSessionFor: (anH2ClientTLSSettings serverNameFor: hostName) speaking: aProtocolName.
	new := self on: (H2SocketTransport connectTo: hostName port: port within: seconds) session: session.
	[ new handshakeWithin: seconds ] ifCurtailed: [ new closeSoon ].
	^ new
]

{ #category : 'constants' }
H2TLSTransport class >> maximumOutputSize [
	"What TLS itself may have to say to another side that does not read."

	^ 65536
]

{ #category : 'instance creation' }
H2TLSTransport class >> on: anH2SocketTransport session: anH2TLSSession [
	"Both belong to me from now on."

	^ self basicNew initializeTransport: anH2SocketTransport session: anH2TLSSession
]

{ #category : 'accessing' }
H2TLSTransport >> applicationProtocol [

	^ session applicationProtocol
]

{ #category : 'closing' }
H2TLSTransport >> close [

	self endBefore: [ transport close ]
]

{ #category : 'closing' }
H2TLSTransport >> closeAtOnce [

	self endBefore: [ transport closeAtOnce ]
]

{ #category : 'closing' }
H2TLSTransport >> closeSoon [

	self endBefore: [ transport closeSoon ]
]

{ #category : 'receiving' }
H2TLSTransport >> decryptInto: aByteArray startingAt: anInteger [

	^ session decryptInto: aByteArray startingAt: anInteger count: aByteArray size - anInteger + 1
]

{ #category : 'accessing' }
H2TLSTransport >> description [

	^ version ifNil: [ 'TLS handshake' ]
]

{ #category : 'closing' }
H2TLSTransport >> destroy [

	[ transport destroy ] ensure: [ session free ]
]

{ #category : 'private' }
H2TLSTransport >> endBefore: aBlock [
	"Tells the other side that nothing more comes, if the network takes it at once."

	[
		[
			session end.
			self sendWithoutWaiting ]
			on: H2TransportError
			do: [ :error | "The connection is gone already" ].
		aBlock value ] ensure: [ session free ]
]

{ #category : 'private' }
H2TLSTransport >> grown: aByteArray [
	"A buffer for a whole record. TLS adds some bytes to it."

	| size |
	size := H2TLSSession maxRecordSize + 1024.
	^ aByteArray size < size
		  ifTrue: [ ByteArray new: size ]
		  ifFalse: [ aByteArray ]
]

{ #category : 'handshake' }
H2TLSTransport >> handshakeWithin: seconds [
	"The system can take a part of the time to judge the certificate of a server."

	| start rest |
	start := Time millisecondClockValue.
	rest := (seconds * 1000) rounded.
	[
		session secondsToWait: rest / 1000.
		self prepare ] whileFalse: [
			rest := (seconds * 1000) rounded - (Time millisecondsSince: start).
			rest > 0 ifFalse: [ H2TLSError signal: ('The TLS handshake was not finished after {1} s' format: { seconds }) ].
			self waitForInput: rest.
			rest := (seconds * 1000) rounded - (Time millisecondsSince: start) max: 1 ]
]

{ #category : 'private' }
H2TLSTransport >> hasOutgoing [
	"Whether there are encrypted bytes to send. Takes them from the session, when those taken before have left."

	outgoingStart > outgoingEnd ifTrue: [
			outgoingEnd = outgoing size ifTrue: [ outgoing := self grown: outgoing ].
			outgoingStart := 1.
			outgoingEnd := session takeOutputInto: outgoing ].
	^ outgoingStart <= outgoingEnd
]

{ #category : 'initialization' }
H2TLSTransport >> initializeTransport: anH2SocketTransport session: anH2TLSSession [
	"A handshake is a few kilobytes, so the two buffers start small, and grow the first time they are full. Many clients that stop in the handshake then cost little."

	self initialize.
	transport := anH2SocketTransport.
	session := anH2TLSSession.
	sending := Semaphore forMutualExclusion.
	isInputLeft := false.
	incoming := ByteArray new: 2048.
	outgoing := ByteArray new: 4096.
	outgoingStart := 1.
	outgoingEnd := 0
]

{ #category : 'testing' }
H2TLSTransport >> isOpen [
	"The end of the connection can be here before I have read what came before it."

	^ session hasEnded not and: [ isInputLeft or: [ transport isOpen ] ]
]

{ #category : 'testing' }
H2TLSTransport >> isSecure [

	^ true
]

{ #category : 'accessing' }
H2TLSTransport >> peerCertificate [

	^ session peerCertificate
]

{ #category : 'opening' }
H2TLSTransport >> prepare [
	"One step of the handshake. Waiting makes sense only when this answers false."

	self takeHandshakeStep ifTrue: [ ^ true ].
	self receive ifTrue: [ ^ self takeHandshakeStep ].
	transport isOpen ifFalse: [ H2TLSError signal: 'The other side has closed the connection during the TLS handshake' ].
	^ false
]

{ #category : 'receiving' }
H2TLSTransport >> receive [
	"Gives the session what the network has. Answers whether there was something."

	| count |
	count := transport receiveInto: incoming startingAt: 1.
	isInputLeft := count > 0.
	isInputLeft ifTrue: [ session receive: incoming count: count ].
	count = incoming size ifTrue: [ incoming := self grown: incoming ].
	^ isInputLeft
]

{ #category : 'receiving' }
H2TLSTransport >> receiveInto: aByteArray startingAt: anInteger [
	"At most one record."

	^ self tellingFailures: [
			  | read |
			  read := self decryptInto: aByteArray startingAt: anInteger.
			  (read = 0 and: [ self receive ]) ifTrue: [ read := self decryptInto: aByteArray startingAt: anInteger ].
			  self sendWithoutWaiting.
			  read ]
]

{ #category : 'accessing' }
H2TLSTransport >> remoteAddress [

	^ transport remoteAddress
]

{ #category : 'sending' }
H2TLSTransport >> send: aByteArray count: count within: seconds [
	"One record after the other."

	| size |
	size := H2TLSSession maxRecordSize.
	1 to: count by: size do: [ :start |
			session encrypt: aByteArray from: start count: (count - start + 1 min: size).
			self sendAllWithin: seconds ]
]

{ #category : 'private' }
H2TLSTransport >> sendAllWithin: seconds [
	"The process that reads can add something at any time, and leaves it to me while I send. So I look again once I have stopped."

	[
		sending critical: [
				[ self hasOutgoing ] whileTrue: [
						| count |
						count := outgoingEnd - outgoingStart + 1.
						transport
							send: outgoing
							startingAt: outgoingStart
							count: count
							within: seconds.
						self sent: count ] ].
		session outputSize > 0 ] whileTrue
]

{ #category : 'private' }
H2TLSTransport >> sendWithoutWaiting [
	"What the network does not take stays for the next time. Another side that makes TLS talk and never listens must not fill the memory."

	(outgoingStart <= outgoingEnd or: [ session outputSize > 0 ]) ifFalse: [ ^ self ].
	sending
		critical: [
				| count |
				[
					self hasOutgoing and: [
							count := transport sendNow: outgoing startingAt: outgoingStart count: outgoingEnd - outgoingStart + 1.
							count > 0 ] ] whileTrue: [ self sent: count ] ]
		ifLocked: [ ].
	session outputSize > self class maximumOutputSize ifTrue: [ H2TLSError signal: 'The other side does not read' ]
]

{ #category : 'private' }
H2TLSTransport >> sent: count [

	outgoingStart := outgoingStart + count
]

{ #category : 'accessing' }
H2TLSTransport >> session [

	^ session
]

{ #category : 'accessing' }
H2TLSTransport >> stallBytes: anInteger [

	transport stallBytes: anInteger
]

{ #category : 'handshake' }
H2TLSTransport >> takeHandshakeStep [
	"Answers whether the handshake is finished. A failure has a message for the other side, which says why."

	| isFinished |
	isFinished := self tellingFailures: [ session handshake ].
	self sendWithoutWaiting.
	(isFinished and: [ version isNil ]) ifTrue: [ version := session version ].
	^ isFinished
]

{ #category : 'accessing' }
H2TLSTransport >> takenAt [

	^ transport takenAt
]

{ #category : 'private' }
H2TLSTransport >> tellingFailures: aBlock [

	^ aBlock
		  on: H2Error
		  do: [ :error |
				  self sendWithoutWaiting.
				  error pass ]
]

{ #category : 'accessing' }
H2TLSTransport >> transport [
	"What carries the encrypted bytes."

	^ transport
]

{ #category : 'receiving' }
H2TLSTransport >> waitForInput: milliseconds [

	transport waitForInput: milliseconds
]

{ #category : 'receiving' }
H2TLSTransport >> wakeReader [

	transport wakeReader
]
