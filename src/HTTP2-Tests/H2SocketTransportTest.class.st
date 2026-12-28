"
I test the transport over sockets of this computer.
"
Class {
	#name : 'H2SocketTransportTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'helpers' }
H2SocketTransportTest >> receive: count from: aTransport [

	| bytes size start |
	bytes := ByteArray new: count.
	size := 0.
	start := Time millisecondClockValue.
	[ size < count and: [ (Time millisecondsSince: start) < 5000 ] ] whileTrue: [
			| received |
			received := aTransport receiveInto: bytes startingAt: size + 1.
			received = 0 ifTrue: [ aTransport waitForInput: 100 ].
			size := size + received ].
	^ bytes first: size
]

{ #category : 'tests' }
H2SocketTransportTest >> testBothWays [

	self withPairDo: [ :client :server |
			client send: #[ 1 2 3 4 ] count: 3 within: 1.
			self assert: (self receive: 3 from: server) equals: #[ 1 2 3 ].
			server send: #[ 5 6 ] count: 2 within: 1.
			self assert: (self receive: 2 from: client) equals: #[ 5 6 ].
			self assert: (client receiveInto: (ByteArray new: 10) startingAt: 1) equals: 0.
			self assert: server peerAddress equals: '127.0.0.1' ]
]

{ #category : 'tests' }
H2SocketTransportTest >> testEndIsSeen [

	self withPairDo: [ :client :server |
			client destroy.
			self deny: client isOpen.
			server waitForInput: 1000.
			self assert: (server receiveInto: (ByteArray new: 10) startingAt: 1) equals: 0.
			self deny: server isOpen.
			self should: [ client send: #[ 1 ] count: 1 within: 1 ] raise: H2TransportError ]
]

{ #category : 'tests' }
H2SocketTransportTest >> testLastBytesArrive [

	self withPairDo: [ :client :server |
			server send: #[ 1 2 3 ] count: 3 within: 1.
			[ server close ] fork.
			self assert: (self receive: 3 from: client) equals: #[ 1 2 3 ] ]
]

{ #category : 'tests' }
H2SocketTransportTest >> testNobodyListens [
	"The system knows it soon, on Windows after two seconds. Nobody has to wait until the time is over."

	| listener port start |
	listener := Socket newTCP.
	listener listenOn: 0 backlogSize: 1 interface: NetNameResolver loopBackAddress.
	port := listener localPort.
	listener destroy.
	start := Time millisecondClockValue.
	self should: [ H2SocketTransport connectTo: 'localhost' port: port within: 30 ] raise: H2TransportError.
	self assert: (Time millisecondsSince: start) < 10000
]

{ #category : 'tests' }
H2SocketTransportTest >> testPeerThatDoesNotRead [

	self withPairDo: [ :client :server |
			| bytes |
			bytes := ByteArray new: 1000000.
			self should: [ [ client send: bytes count: bytes size within: 0.1 ] repeat ] raise: H2TransportError ]
]

{ #category : 'tests' }
H2SocketTransportTest >> testPeerThatReadsSlowly [
	"The time counts from the last bytes that were taken, for a slow reader needs longer than that for all of them."

	self withPairDo: [ :client :server |
			| bytes size writer failure received |
			bytes := ByteArray new: 100000.
			size := 12000000.
			writer := [
				          [ client send: (ByteArray new: size) count: size within: 0.5 ]
					          on: H2TransportError
					          do: [ :error | failure := error ] ] forkAt: Processor activePriority + 1.
			received := 0.
			[ failure isNil and: [ received < size ] ] whileTrue: [
					received := received + (server receiveInto: bytes startingAt: 1).
					(Delay forMilliseconds: 10) wait ].
			writer terminate.
			self assert: failure isNil.
			self assert: received equals: size ]
]

{ #category : 'tests' }
H2SocketTransportTest >> testReadsWhileItWaitsToWrite [
	"One wait takes the place of the other in the virtual machine, see H2SocketTransport."

	self withPairDo: [ :client :server |
			| bytes writer received |
			bytes := ByteArray new: 5000000.
			writer := [ client send: bytes count: bytes size within: 20 ] forkAt: Processor activePriority + 1.
			received := 0.
			[
				server send: #[ 9 ] count: 1 within: 1.
				self assert: (self receive: 1 from: client) equals: #[ 9 ].
				received := received + (self receive: 500000 from: server) size.
				received < bytes size ] whileTrue.
			self assert: received equals: bytes size.
			writer terminate ]
]

{ #category : 'helpers' }
H2SocketTransportTest >> withPairDo: aBlock [
	"A listener with a backlog of 1 turns into the connection itself, in the virtual machine."

	| listener client server |
	listener := Socket newTCP.
	[
		listener listenOn: 0 backlogSize: 5 interface: NetNameResolver loopBackAddress.
		client := H2SocketTransport connectTo: 'localhost' port: listener localPort within: 5.
		server := H2SocketTransport on: (listener waitForAcceptFor: 5).
		aBlock value: client value: server ] ensure: [
			listener destroy.
			client ifNotNil: [ client destroy ].
			server ifNotNil: [ server destroy ] ]
]
