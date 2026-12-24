"
I am an H2Client that opens no socket. For each new connection, my connector gets the other end of an H2MemoryTransport, and does with it what the test needs.

	(H2MemoryClient to: 'http://localhost')
		connector: [ :transport | H2RawPeer on: transport ];
		yourself
"
Class {
	#name : 'H2MemoryClient',
	#superclass : 'H2Client',
	#instVars : [
		'connector'
	],
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'accessing' }
H2MemoryClient >> connector: aBlock [

	connector := aBlock
]

{ #category : 'connecting' }
H2MemoryClient >> openTransport [

	| ends |
	ends := H2MemoryTransport pair.
	connector value: ends first.
	^ ends second
]
