"
I am an end of a connection in the image that waits inside of #receiveInto:startingAt:, as a transport does that reads from a stream.

	ends := H2WaitingTransport pair.
	ends first send: #[ 1 2 3 ] count: 3 within: 1.
	ends second receiveInto: (ByteArray new: 10) startingAt: 1
"
Class {
	#name : 'H2WaitingTransport',
	#superclass : 'H2MemoryTransport',
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'receiving' }
H2WaitingTransport >> receiveInto: aByteArray startingAt: anInteger [

	60 milliSeconds wait.
	^ super receiveInto: aByteArray startingAt: anInteger
]
