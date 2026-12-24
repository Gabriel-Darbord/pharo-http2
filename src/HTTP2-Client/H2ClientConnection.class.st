"
I am a connection seen by the client. Many processes can ask for a new stream at the same time.

	connection := H2ClientConnection on: (H2SocketTransport connectTo: 'localhost' port: 8080 within: 10) limits: H2Limits new.
	connection startAt: Processor userInterruptPriority.
	connection newStream

The server says how many streams it takes at the same time. The others wait in the order in which they were asked for, and have no number yet. Until the server has said its limit I open 100 of them: RFC 9113, 6.5.2, asks servers to take that many, and one that takes less refuses the others without doing anything.

- nextId: the number of the next stream, always odd;
- unopened: the streams that wait;
- servedAt: when the server last did something for one of my streams. Those that wait count their time from there.
"
Class {
	#name : 'H2ClientConnection',
	#superclass : 'H2Connection',
	#instVars : [
		'nextId',
		'unopened',
		'refused',
		'answeredCount',
		'servedAt'
	],
	#category : 'HTTP2-Client-Requests',
	#package : 'HTTP2-Client',
	#tag : 'Requests'
}

{ #category : 'accessing' }
H2ClientConnection class >> sideName [

	^ 'client'
]

{ #category : 'accessing' }
H2ClientConnection >> answeredCount [
	"How many requests have got at least the headers of their answer."

	^ answeredCount
]

{ #category : 'frames' }
H2ClientConnection >> changeSetting: aNumber to: aValue [
	"RFC 9113, 6.5.2"

	(aNumber = H2Settings enablePush and: [ aValue ~= 0 ]) ifTrue: [
		H2ConnectionError protocolError: 'A server cannot set ENABLE_PUSH' ].
	^ super changeSetting: aNumber to: aValue
]

{ #category : 'times' }
H2ClientConnection >> checkTimes [

	super checkTimes.
	lock critical: [ unopened copy do: [ :each | each checkTimes ] ]
]

{ #category : 'streams' }
H2ClientConnection >> countAnswer [

	answeredCount := answeredCount + 1
]

{ #category : 'ending' }
H2ClientConnection >> endIfDrained [

	unopened ifEmpty: [ super endIfDrained ]
]

{ #category : 'streams' }
H2ClientConnection >> endStreamsBecause: aFailure [
	"When the server never spoke HTTP/2, those that wait must learn it too."

	isEstablished
		ifTrue: [ self takeNoMore ]
		ifFalse: [ self takeNoMoreBecause: aFailure ].
	super endStreamsBecause: aFailure
]

{ #category : 'testing' }
H2ClientConnection >> hasFailedToStart [
	"Whether I ended before the server said that it speaks HTTP/2."

	^ isEstablished not and: [ failure isNotNil ]
]

{ #category : 'initialization' }
H2ClientConnection >> initialize [

	super initialize.
	nextId := 1.
	answeredCount := 0.
	servedAt := openedAt.
	unopened := OrderedCollection new.
	refused := OrderedCollection new
]

{ #category : 'testing' }
H2ClientConnection >> isIdle [
	"Whether nobody uses me."

	^ streams isEmpty and: [ unopened isEmpty ]
]

{ #category : 'streams' }
H2ClientConnection >> isIdle: anInteger [
	"The even numbers are for server push, which is off."

	^ anInteger even or: [ anInteger >= nextId ]
]

{ #category : 'streams' }
H2ClientConnection >> maximumStreams [

	^ remoteSettings maximumStreams ifNil: [
			  isEstablished
				  ifTrue: [ SmallInteger maxVal ]
				  ifFalse: [ 100 ] ]
]

{ #category : 'streams' }
H2ClientConnection >> newStream [
	"It gets its number and its place among the others once it has headers. Signals H2StreamEnded when I take no more streams."

	isDraining ifTrue: [ ^ self noMoreStreams signal ].
	^ H2ClientStream on: self
]

{ #category : 'streams' }
H2ClientConnection >> newStreamFor: streamId [

	H2ConnectionError protocolError: 'A server cannot open a stream'
]

{ #category : 'streams' }
H2ClientConnection >> noMoreStreams [

	^ H2StreamEnded unprocessedCode: H2ErrorCode refusedStream text: 'The connection takes no more requests'
]

{ #category : 'streams' }
H2ClientConnection >> noteService [
	"The server has done something for one of the streams."

	servedAt := Time millisecondClockValue
]

{ #category : 'streams' }
H2ClientConnection >> openStreams [
	"As many as the server takes. The process that reads can be in a long wait, and has to look at the times of the streams."

	streams isEmpty ifTrue: [ transport wakeReader ].
	[ unopened isNotEmpty and: [ streams size < self maximumStreams ] ] whileTrue: [
			| stream |
			stream := unopened removeFirst.
			self noteService.
			self open: stream as: nextId.
			nextId := nextId + 2.
			self streamCanWrite: stream ].
	nextId > H2Settings largestWindowSize ifTrue: [ self takeNoMore ]
]

{ #category : 'running' }
H2ClientConnection >> ownSettings [
	"A server can push nothing to me."

	^ {
		  (H2Settings enablePush -> 0).
		  (H2Settings initialWindowSize -> limits streamWindow).
		  (H2Settings maximumHeaderListSize -> limits maximumHeaderListSize) }
]

{ #category : 'running' }
H2ClientConnection >> readPreface [
	"A frame of an HTTP/2 server starts with a zero."

	(reader startsWith: 'HTTP/' asByteArray) ifTrue: [ H2NotSupported signalFor: 'The server speaks HTTP/1.1, not HTTP/2' ]
]

{ #category : 'frames' }
H2ClientConnection >> receiveGoAway: aFrame [
	"The server has done nothing with the streams after the last one that it names."

	| reason |
	self takeNoMore.
	reason := H2StreamEnded unprocessedCode: aFrame code text: 'The server ends the connection: ' , aFrame detail.
	streams values do: [ :each |
			each id > aFrame lastStreamId ifTrue: [
					refused add: each.
					each failWith: reason.
					self streamIsOver: each ignoring: true ] ].
	super receiveGoAway: aFrame
]

{ #category : 'frames' }
H2ClientConnection >> receiveSettings: aFrame [

	super receiveSettings: aFrame.
	self openStreams
]

{ #category : 'streams' }
H2ClientConnection >> servedAt [
	"When the server last did something for any of the streams: it gave one a place, sent a part of an answer, or took a part of a request. On the clock of milliseconds."

	^ servedAt max: bodies at
]

{ #category : 'ending' }
H2ClientConnection >> signalNotSupportedAfter: aFailure [
	"Does nothing when the server speaks HTTP/2, or when something else went wrong. A server can also want HTTP/1.1 for one request only."

	(self hasFailedToStart and: [ aFailure needsHTTP11 ]) ifTrue: [ H2NotSupported signalFor: aFailure messageText ]
]

{ #category : 'streams' }
H2ClientConnection >> streamHasHeaders: aStream [
	"A server ends the connection when the headers of a stream come after those of a higher number (RFC 9113, 5.1.1). So the streams get their numbers in the order of their headers."

	lock critical: [
			aStream isClosed ifTrue: [ ^ self ].
			isDraining ifTrue: [
					refused add: aStream.
					^ aStream failWith: self noMoreStreams ].
			unopened addLast: aStream.
			self openStreams ]
]

{ #category : 'streams' }
H2ClientConnection >> streamIsOver: aStream ignoring: aBoolean [

	aStream id ifNil: [ unopened remove: aStream ifAbsent: [ ] ].
	super streamIsOver: aStream ignoring: aBoolean.
	self openStreams
]

{ #category : 'streams' }
H2ClientConnection >> takeNoMore [
	"The streams that wait have to go to another connection."

	self takeNoMoreBecause:
		(H2StreamEnded code: H2ErrorCode refusedStream text: 'The server takes no more requests on this connection')
]

{ #category : 'streams' }
H2ClientConnection >> takeNoMoreBecause: aFailure [

	| waiting |
	isDraining := true.
	waiting := unopened.
	unopened := OrderedCollection new.
	refused addAll: waiting.
	waiting do: [ :each | each failWith: aFailure ]
]

{ #category : 'streams' }
H2ClientConnection >> takeRefusedStreams [
	"Those that failed because the server ends the connection, and that it did nothing with. Whoever asks first gets them."

	| result |
	^ lock critical: [
			  result := refused.
			  refused := OrderedCollection new.
			  result ]
]

{ #category : 'accessing' }
H2ClientConnection >> waitingCount [
	"How many streams wait until the server takes them."

	^ unopened size
]

{ #category : 'running' }
H2ClientConnection >> writePreface [

	buffer nextPutAll: self class preface
]
