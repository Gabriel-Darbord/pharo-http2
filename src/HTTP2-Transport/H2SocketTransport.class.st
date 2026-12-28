"
I carry the bytes of a connection over TCP, without TLS.

	H2SocketTransport connectTo: 'localhost' port: 8080 within: 10

The virtual machine keeps one wait for each socket, the last one (aioHandle in its sources). A process that waits to write is then never told that it can, once another process has looked for bytes to read. In the same way a write that finds no room takes the place of the wait of the process that reads. So the one that waits to write tries again every few milliseconds, and each time wakes the one that reads, so that it asks again too. This only happens while the other side does not read.
"
Class {
	#name : 'H2SocketTransport',
	#superclass : 'H2Transport',
	#instVars : [
		'socket',
		'remoteAddress'
	],
	#category : 'HTTP2-Transport-Transport',
	#package : 'HTTP2-Transport',
	#tag : 'Transport'
}

{ #category : 'private' }
H2SocketTransport class >> addressOf: hostName within: seconds [
	"An unknown name can also come back as nil, which fails in Pharo."

	^ [ NetNameResolver addressForName: hostName timeout: (seconds ceiling max: 1) ]
		  on: Error
		  do: [ H2TransportError signal: 'No address was found for ' , hostName ]
]

{ #category : 'private' }
H2SocketTransport class >> connectOnWindows: aSocket to: address port: port within: seconds [
	"There the virtual machine never tells that nobody accepts the connection. But a socket that Windows has given up has no address of the other side any more, and one that still waits has it."

	| start |
	start := Time millisecondClockValue.
	aSocket connectNonBlockingTo: address port: port.
	[
		aSocket waitForConnectionFor: 0.1 ifClosed: [ ConnectionClosed signal: 'The connection was refused' ] ifTimedOut: [ ].
		aSocket isConnected ] whileFalse: [
			(aSocket remoteAddress allSatisfy: [ :each | each = 0 ]) ifTrue: [
				ConnectionClosed signal: 'Nobody has accepted the connection' ].
			(Time millisecondsSince: start) > (seconds * 1000) ifTrue: [ ConnectionTimedOut signal: 'There was no answer in time' ] ]
]

{ #category : 'instance creation' }
H2SocketTransport class >> connectTo: hostName port: port within: seconds [
	"Signals H2TransportError when there is no connection after this time."

	| socket address |
	address := self addressOf: hostName within: seconds.
	socket := Socket newTCP.
	[
		OSPlatform current isWindows
			ifTrue: [
					self
						connectOnWindows: socket
						to: address
						port: port
						within: seconds ]
			ifFalse: [ socket connectTo: address port: port waitForConnectionFor: seconds ] ]
		on: Error
		do: [ :error |
				socket destroy.
				H2TransportError signal: ('Cannot connect to {1}:{2}. {3}' format: {
							 hostName.
							 port.
							 error messageText }) ].
	^ self on: socket
]

{ #category : 'accessing' }
H2SocketTransport class >> lingerMilliseconds [
	"How long the last bytes have to reach the other side."

	^ 1000
]

{ #category : 'accessing' }
H2SocketTransport class >> millisecondsBetweenAttempts [

	^ 5
]

{ #category : 'instance creation' }
H2SocketTransport class >> on: aSocket [
	"The socket is connected. It belongs to me from now on."

	^ self basicNew initializeSocket: aSocket
]

{ #category : 'accessing' }
H2SocketTransport class >> shortLingerMilliseconds [
	"The same for another side that has said that it leaves. What it sent before must not break the connection either."

	^ 50
]

{ #category : 'closing' }
H2SocketTransport >> close [

	self closeWithin: self class lingerMilliseconds
]

{ #category : 'closing' }
H2SocketTransport >> closeAtOnce [
	"I read what is here already, for the reason that #closeWithin: gives, but not for ever."

	| rest |
	rest := ByteArray new: 4096.
	16 timesRepeat: [ (self receiveInto: rest startingAt: 1) = 0 ifTrue: [ ^ self destroy ] ].
	self destroy
]

{ #category : 'closing' }
H2SocketTransport >> closeSoon [

	self closeWithin: self class shortLingerMilliseconds
]

{ #category : 'closing' }
H2SocketTransport >> closeWithin: milliseconds [
	"When a socket closes with bytes that nobody has read, the system tells the other side that the connection is broken, and the last bytes that we sent can be lost. So I read for a short time what still comes, until the other side closes too."

	| start rest |
	start := Time millisecondClockValue.
	rest := ByteArray new: 4096.
	[ self isOpen and: [ (Time millisecondsSince: start) < milliseconds ] ] whileTrue: [
		(self receiveInto: rest startingAt: 1) = 0 ifTrue: [ self waitForInput: 10 ] ].
	self destroy
]

{ #category : 'closing' }
H2SocketTransport >> destroy [

	socket destroy
]

{ #category : 'private' }
H2SocketTransport >> ifBroken: brokenBlock do: aBlock [
	"Another process can destroy the socket at any moment, which makes its primitives fail."

	^ aBlock
		  on: NetworkError , SocketError , PrimitiveFailed
		  do: [ brokenBlock value ]
]

{ #category : 'initialization' }
H2SocketTransport >> initializeSocket: aSocket [
	"Small writes go out at once too. Without the option, the system holds a small write back until the other side has confirmed the one before (Nagle's algorithm), and Linux can take 40 ms to confirm. The address of the other side is only known while the socket is open."

	self initialize.
	socket := aSocket.
	self ifBroken: [ ] do: [
			remoteAddress := socket remoteAddress.
			socket setOption: 'TCP_NODELAY' value: true ]
]

{ #category : 'testing' }
H2SocketTransport >> isOpen [

	^ socket isConnected
]

{ #category : 'receiving' }
H2SocketTransport >> receiveInto: aByteArray startingAt: anInteger [

	^ self ifBroken: [ 0 ] do: [
			  socket dataAvailable
				  ifTrue: [
						  socket
							  primSocket: socket socketHandle
							  receiveDataInto: aByteArray
							  startingAt: anInteger
							  count: aByteArray size - anInteger + 1 ]
				  ifFalse: [ 0 ] ]
]

{ #category : 'accessing' }
H2SocketTransport >> remoteAddress [

	^ remoteAddress
]

{ #category : 'sending' }
H2SocketTransport >> send: aByteArray count: count within: seconds [

	self
		send: aByteArray
		startingAt: 1
		count: count
		within: seconds
]

{ #category : 'sending' }
H2SocketTransport >> send: aByteArray startingAt: anInteger count: count within: seconds [
	"The time begins again when enough was taken, for a slow reader is not one that has gone."

	| start sent |
	start := Time millisecondClockValue.
	sent := 0.
	[ sent < count ] whileTrue: [
			| size |
			size := self sendNow: aByteArray startingAt: anInteger + sent count: count - sent.
			sent := sent + size.
			size > 0 ifFalse: [ self waitForRoomSince: (start max: self takenAt) within: seconds ] ]
]

{ #category : 'sending' }
H2SocketTransport >> sendNow: aByteArray startingAt: anInteger count: count [
	"Does not wait. Answers how many bytes were taken, 0 when there is no room."

	| size |
	size := self ifBroken: [ self signalClosed ] do: [
			         socket isConnected ifFalse: [ self signalClosed ].
			         socket
				         primSocket: socket socketHandle
				         sendData: aByteArray
				         startIndex: anInteger
				         count: count ].
	taken add: size.
	^ size
]

{ #category : 'sending' }
H2SocketTransport >> signalClosed [

	H2TransportError signal: 'The other side has closed the connection'
]

{ #category : 'receiving' }
H2SocketTransport >> waitForInput: milliseconds [

	| reading |
	reading := socket readSemaphore ifNil: [ ^ self ].
	self ifBroken: [ ] do: [
			socket dataAvailable ifTrue: [ ^ self ].
			socket isConnected ifFalse: [ ^ self ] ].
	reading waitTimeoutMilliseconds: milliseconds
]

{ #category : 'sending' }
H2SocketTransport >> waitForRoom [
	"See my comment for the reader."

	self wakeReader.
	socket writeSemaphore ifNotNil: [ :semaphore | semaphore waitTimeoutMilliseconds: self class millisecondsBetweenAttempts ]
]

{ #category : 'sending' }
H2SocketTransport >> waitForRoomSince: aTime within: seconds [

	(Time millisecondsSince: aTime) > (seconds * 1000) ifTrue: [
		H2TransportError signal: ('The network has taken nothing, or too little, for {1} s, so the other side does not read' format: { seconds }) ].
	self waitForRoom
]

{ #category : 'receiving' }
H2SocketTransport >> wakeReader [

	socket readSemaphore ifNotNil: [ :semaphore | semaphore signal ]
]
