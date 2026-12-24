"
I am a small HTTP/1.1 server of this machine for one test, with TLS or without it. I answer one request on each connection, one after the other.

	server := H2HTTP11Server context: aTestTLSContext handler: [ :request | ZnResponse ok: (ZnEntity text: 'old') ].
	server requests size.
	server stop
"
Class {
	#name : 'H2HTTP11Server',
	#superclass : 'Object',
	#instVars : [
		'listener',
		'context',
		'process',
		'requests',
		'handler'
	],
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'instance creation' }
H2HTTP11Server class >> context: anH2TestTLSContext handler: aBlock [
	"Without a context there is no TLS."

	^ self basicNew initializeContext: anH2TestTLSContext handler: aBlock
]

{ #category : 'initialization' }
H2HTTP11Server >> initializeContext: anH2TestTLSContext handler: aBlock [

	self initialize.
	context := anH2TestTLSContext.
	handler := aBlock.
	requests := OrderedCollection new.
	listener := Socket newTCP.
	listener
		setOption: 'SO_REUSEADDR' value: true;
		listenOn: 0 backlogSize: 20 interface: NetNameResolver loopBackAddress.
	process := [ [ self serveNext ] repeat ] newProcess
		           priority: Processor userInterruptPriority;
		           name: 'HTTP/1.1 test server';
		           resume;
		           yourself
]

{ #category : 'accessing' }
H2HTTP11Server >> port [

	^ listener localPort
]

{ #category : 'accessing' }
H2HTTP11Server >> requests [
	"The ZnRequests that I got."

	^ requests
]

{ #category : 'running' }
H2HTTP11Server >> responseFor: aChannel [
	"The preface of HTTP/2 is a request that Zinc does not know."

	| request |
	request := [ ZnRequest readFrom: (H2BodyReadStream on: aChannel) ]
		           on: Error
		           do: [ :error | ^ ZnResponse statusLine: ZnStatusLine badRequest ].
	requests add: request.
	^ handler value: request
]

{ #category : 'running' }
H2HTTP11Server >> serve: aTransport [

	| channel out |
	context ifNotNil: [ aTransport handshakeWithin: 5 ].
	channel := H2TransportChannel on: aTransport timeout: 5 deadline: nil.
	out := H2BodyWriteStream on: channel.
	(self responseFor: channel) writeOn: out.
	out flush
]

{ #category : 'running' }
H2HTTP11Server >> serveNext [

	| socket transport |
	socket := (listener waitForAcceptFor: 1) ifNil: [ ^ self ].
	transport := H2SocketTransport on: socket.
	context ifNotNil: [ transport := H2TLSTransport on: transport session: context newSession ].
	[
		[ self serve: transport ]
			on: Error
			do: [ :error | error return ] ] ensure: [ transport closeSoon ]
]

{ #category : 'closing' }
H2HTTP11Server >> stop [

	process terminate.
	listener destroy
]
