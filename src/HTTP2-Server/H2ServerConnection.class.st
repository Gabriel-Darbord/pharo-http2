"
I am a connection seen by the server. Each request runs in a process of its own, and the process that reads never waits for one.

What handles the requests is my server. It gets #handleStream: in the new process, and #connectionIsOver: once at the end.

A client can speak HTTP/1.1, when my server says #acceptHTTP11. The handshake of TLS tells what the client speaks, or else the first bytes do, for they are not those with which HTTP/2 begins. Then I give the transport to an H1ServerConnection, which takes my place in the server, and I am over. The server is told with #connection:becomes:.

A request that the client has cancelled still runs until its handler is done. So it counts for the limit of streams too: else a client could start any number of handlers by opening streams and resetting them at once (CVE-2023-44487).

To end gently I first say that I will end, with a GOAWAY that refuses nothing, and a PING. When the answer to the PING has come, all requests that the client had sent before it knew are here. Then a second GOAWAY says which one is the last (RFC 9113, 6.8).

- budget: the bytes that the bodies of my requests hold, an H2Budget;
- runningCount: how many handlers run;
- lastCallAt: when the first GOAWAY was sent;
- isRefusing: the second one was sent;
- acceptsHTTP11: whether a client may speak it. Without it, such a client gets an error of HTTP/2;
- successor: the H1ServerConnection that has my transport, or nil.
"
Class {
	#name : 'H2ServerConnection',
	#superclass : 'H2Connection',
	#instVars : [
		'server',
		'runningCount',
		'lastCallAt',
		'isRefusing',
		'budget',
		'successor',
		'acceptsHTTP11'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'accessing' }
H2ServerConnection class >> lastCallPayload [
	"The 8 bytes of the PING that belongs to the first GOAWAY."

	^ #[ 108 97 115 116 99 97 108 108 ]
]

{ #category : 'accessing' }
H2ServerConnection class >> sideName [

	^ 'server'
]

{ #category : 'initialization' }
H2ServerConnection >> acceptHTTP11 [
	"My server knows #connection:becomes:. Its settings of TLS have to accept it too."

	acceptsHTTP11 := true
]

{ #category : 'testing' }
H2ServerConnection >> acceptsHTTP11 [
	"A connection from before a version that knows this was loaded has nil."

	^ acceptsHTTP11 ifNil: [ false ]
]

{ #category : 'accessing' }
H2ServerConnection >> budget [
	"The bytes that the bodies of my requests hold, or are to hold."

	^ budget
]

{ #category : 'times' }
H2ServerConnection >> checkTimes [
	"The client has one second to answer the PING."

	super checkTimes.
	lock critical: [ (self is: lastCallAt olderThan: 1) ifTrue: [ self refuseNewStreams ] ]
]

{ #category : 'accessing' }
H2ServerConnection >> clientCertificate [
	"What the client has shown, an H2TLSCertificate, or nil. The settings of the server say whether a client is asked, see H2ServerTLSSettings."

	^ transport peerCertificate
]

{ #category : 'ending' }
H2ServerConnection >> drain [

	lock critical: [
			successor ifNotNil: [ ^ successor drain ].
			isDraining ifTrue: [ ^ self ].
			isDraining := true.
			lastCallAt := Time millisecondClockValue.
			self send: (H2GoAwayFrame lastStreamId: H2Settings largestWindowSize code: H2ErrorCode noError text: '').
			self send: (H2PingFrame payload: self class lastCallPayload) ]
]

{ #category : 'ending' }
H2ServerConnection >> endIfDrained [

	isRefusing ifTrue: [ super endIfDrained ]
]

{ #category : 'running' }
H2ServerConnection >> finish [
	"The transport is not mine any more when I have a successor."

	successor ifNil: [ ^ super finish ].
	lock critical: [
			isOver := true.
			changed signalAll ]
]

{ #category : 'running' }
H2ServerConnection >> giveTransportAway [
	"The client speaks HTTP/1.1. My successor takes all from here, and I have not sent a byte."

	lock critical: [
			isEnding ifFalse: [
					isEnding := true.
					successor := self newSuccessor.
					server connection: self becomes: successor.
					successor startAt: Processor activePriority.
					isDraining ifTrue: [ successor drain ] ] ].
	H2ConnectionOver signal
]

{ #category : 'streams' }
H2ServerConnection >> handle: aStream [

	[ server handleStream: aStream ] ensure: [
			aStream
				handlerIsOver;
				releaseRoom.
			lock critical: [ self handlerIsOver ] ]
]

{ #category : 'streams' }
H2ServerConnection >> handlerIsOver [
	"The lock is held."

	runningCount := runningCount - 1
]

{ #category : 'initialization' }
H2ServerConnection >> initialize [

	super initialize.
	budget := H2Budget new.
	runningCount := 0.
	isRefusing := acceptsHTTP11 := false
]

{ #category : 'testing' }
H2ServerConnection >> isClientModern [
	"Whether the client speaks HTTP/2. In TLS it has said so in the handshake. Without TLS its first bytes say it (RFC 9113, 3.3 and 3.4)."

	^ transport isSecure
		  ifTrue: [ transport applicationProtocol = 'h2' ]
		  ifFalse: [ reader startsWith: self class preface ]
]

{ #category : 'streams' }
H2ServerConnection >> isIdle: anInteger [

	^ (anInteger even or: [ anInteger > lastRemoteStreamId ]) and: [ (closedStreams includes: anInteger) not ]
]

{ #category : 'running' }
H2ServerConnection >> isOverNow [

	server connectionIsOver: self
]

{ #category : 'accessing' }
H2ServerConnection >> largeHeadersAnswer [
	"The headers that answer a request with too many of them, or nil."

	^ server largeHeadersAnswer
]

{ #category : 'streams' }
H2ServerConnection >> newStream [

	^ H2ServerStream on: self
]

{ #category : 'streams' }
H2ServerConnection >> newStreamFor: streamId [
	"RFC 9113, 5.1.1 and 5.1.2"

	| stream |
	streamId even ifTrue: [ H2ConnectionError protocolError: 'A client opens streams with odd numbers' ].
	streamId > lastRemoteStreamId ifFalse: [
		H2ConnectionError protocolError: 'The number of a new stream is lower than the last one' ].
	isRefusing ifTrue: [
			closedStreams remember: streamId window: self initialReceiveWindow.
			^ nil ].
	lastRemoteStreamId := streamId.
	(streams size max: runningCount) >= limits maximumStreams ifTrue: [
		H2StreamError signalCode: H2ErrorCode refusedStream text: 'Too many streams' streamId: streamId ].
	stream := self newStream.
	self open: stream as: streamId.
	^ stream
]

{ #category : 'running' }
H2ServerConnection >> newSuccessor [

	^ (H1ServerConnection on: transport limits: limits)
		  server: server;
		  log: log;
		  startWith: reader unreadBytes since: openedAt;
		  yourself
]

{ #category : 'running' }
H2ServerConnection >> openTransport [
	"The server hears why a client did not come through the handshake of TLS, unless this side ended it. Then the client says what it speaks."

	[ super openTransport ]
		on: H2ConnectionOver , H2ConnectionError , H2TransportError
		do: [ :error |
				(failure isNil or: [ failure code ~= H2ErrorCode noError ]) ifTrue: [
					server handshakeOf: self failedBecause: (failure ifNil: [ error ]) ].
				error pass ].
	(self acceptsHTTP11 and: [ self isClientModern not ]) ifTrue: [ self giveTransportAway ]
]

{ #category : 'running' }
H2ServerConnection >> readPreface [

	reader skipPreface: self class preface
]

{ #category : 'frames' }
H2ServerConnection >> receiveGoAway: aFrame [
	"The client asks nothing more, and gets the answers that it waits for."

	isRefusing := true.
	super receiveGoAway: aFrame
]

{ #category : 'frames' }
H2ServerConnection >> receivePingAcknowledgment: aFrame [

	(isDraining and: [ aFrame payload = self class lastCallPayload ]) ifTrue: [ self refuseNewStreams ]
]

{ #category : 'ending' }
H2ServerConnection >> refuseNewStreams [
	"Every request that the client could send before it knew is here."

	isRefusing ifTrue: [ ^ self ].
	isRefusing := true.
	self send: (H2GoAwayFrame lastStreamId: lastRemoteStreamId code: H2ErrorCode noError text: '').
	self endIfDrained
]

{ #category : 'accessing' }
H2ServerConnection >> runningCount [

	^ runningCount
]

{ #category : 'accessing' }
H2ServerConnection >> server: anObject [

	server := anObject
]

{ #category : 'streams' }
H2ServerConnection >> startHandlerOf: aStream [
	"The lock is held."

	(server makeRoomFor: aStream) ifFalse: [
		H2StreamError signalCode: H2ErrorCode refusedStream text: 'The requests hold too many bytes' streamId: aStream id ].
	runningCount := runningCount + 1.
	self fork: [ self handle: aStream ] at: server handlerPriority named: 'request'
]

{ #category : 'running' }
H2ServerConnection >> startWriter [
	"With a successor, nothing of mine may go out."

	successor ifNil: [ super startWriter ] ifNotNil: [ writerProcess terminate ]
]

{ #category : 'ending' }
H2ServerConnection >> stop [

	super stop.
	successor ifNotNil: [ successor stop ]
]

{ #category : 'streams' }
H2ServerConnection >> tell: aBlock thatIsAbandoned: aStream because: aFailure [
	"The block can terminate the handler. So it waits for the lock first, and goes before the handler: that one is then in the middle of nothing. The handler can have ended meanwhile, and then its work must stay as it is."

	self
		fork: [
				lock critical: [ ].
				aStream isHandlerOver ifFalse: [ server tell: aBlock about: aFailure of: aStream ] ]
		at: server handlerPriority + 1
		named: 'abandoned request'
]

{ #category : 'ending' }
H2ServerConnection >> waitUntilOver: milliseconds [

	^ successor ifNil: [ super waitUntilOver: milliseconds ] ifNotNil: [ successor waitUntilOver: milliseconds ]
]
