"
I am the connection of a client that speaks HTTP/1.1. An H2ServerConnection gives me its transport when it hears that. The rest of the server sees no difference: the same handlers run, and the same H2ServerLimits hold.

	server := H2Server on: 8080.
	server start.
	ZnEasy get: 'http://localhost:8080/'

HTTP/1.1 has one request at a time, so I have one stream at most, an H1ServerStream. The next request waits until the answer of the one before has left, and until fewer handlers run than the limit of streams allows. No window is told to the client: I stop reading when it is full.

What HTTP/2 says with a frame, HTTP/1.1 can mostly say only with the end of the connection. So I end after an answer when the client asks for it, when it speaks HTTP/1.0, when the server stops, and when the answer was complete before the body of the request. An answer that fails in the middle ends the connection too, so that the client does not take it for a whole one.

I ignore a client that asks to change to HTTP/2 (Upgrade: h2c), as RFC 9113 says: it gets its answer in HTTP/1.1.

- isRefused: the last request could not be read, and nothing is read after it;
- isEndTold: the last answer is complete, and says that the connection ends after it.

"
Class {
	#name : 'H1ServerConnection',
	#superclass : 'H2ServerConnection',
	#instVars : [
		'isRefused',
		'isEndTold'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'accessing' }
H1ServerConnection class >> statusOf: anErrorCode [
	"The status that says the same as an error of HTTP/2, or nil when no answer makes sense."

	^ {
		  (H2ErrorCode protocolError -> 400).
		  (H2ErrorCode internalError -> 500).
		  (H2ErrorCode refusedStream -> 503).
		  (H2ErrorCode enhanceYourCalm -> 503) }
		  detect: [ :each | each key = anErrorCode ]
		  ifFound: [ :each | each value ]
		  ifNone: [ nil ]
]

{ #category : 'accessing' }
H1ServerConnection >> buffer [

	^ buffer
]

{ #category : 'times' }
H1ServerConnection >> checkIdle [
	"The next request can wait here for a handler, and then the client has asked for something."

	self hasRoomForRequest ifTrue: [ super checkIdle ]
]

{ #category : 'times' }
H1ServerConnection >> checkPeer [
	"HTTP/1.1 has no way to ask whether the client is there."

	
]

{ #category : 'private' }
H1ServerConnection >> closeTransport [
	"A client that knows that its answer was the last one closes too, and until then it can still send. Every other client waits for me."

	(isEndTold and: [ reader isFinished not ])
		ifTrue: [ transport close ]
		ifFalse: [ transport closeAtOnce ]
]

{ #category : 'streams' }
H1ServerConnection >> currentStream [
	"The one whose answer has not left yet, or nil."

	^ lock critical: [ streams isEmpty ifFalse: [ streams anyOne ] ]
]

{ #category : 'frames' }
H1ServerConnection >> decode: aFrame [
	"HTTP/1.1 does not compress its headers, so my reader knows them."

	^ aFrame headers
]

{ #category : 'ending' }
H1ServerConnection >> drain [

	lock critical: [ self refuseNewStreams ]
]

{ #category : 'ending' }
H1ServerConnection >> endIfDrained [
	"Not before the answer has left. The time to send it is that of the network, see H2Limits>>#stallSeconds."

	buffer isEmpty ifTrue: [ super endIfDrained ]
]

{ #category : 'streams' }
H1ServerConnection >> endStream: streamId because: aStreamError [
	"There can be too many requests to open a stream for this one."

	(streams includesKey: streamId) ifTrue: [ ^ super endStream: streamId because: aStreamError ].
	self
		countNuisance;
		refuseWithStatus: (self class statusOf: aStreamError code)
]

{ #category : 'writing' }
H1ServerConnection >> fillBuffer [
	"The answer before has left."

	lock critical: [ self endIfDrained ].
	^ super fillBuffer
]

{ #category : 'streams' }
H1ServerConnection >> handlerIsOver [
	"The time without a request begins now, for the next one could not start before."

	super handlerIsOver.
	streamsAt := Time millisecondClockValue.
	self wakeReader
]

{ #category : 'streams' }
H1ServerConnection >> hasRoomForRequest [
	"Whether the answer to the last request has left. A handler can still work after that, and mostly does for a moment. It counts for the limit of streams, but the client cannot know that. So the next request waits for it, where HTTP/2 refuses."

	^ streams isEmpty and: [ runningCount = 0 or: [ runningCount < limits maximumStreams ] ]
]

{ #category : 'initialization' }
H1ServerConnection >> initialize [
	"There are no settings, so nobody waits for them, and no window of the client."

	super initialize.
	isFirstFrame := isRefused := isEndTold := false.
	isAcknowledged := true.
	remoteSettings at: H2Settings initialWindowSize put: H2Settings largestWindowSize
]

{ #category : 'testing' }
H1ServerConnection >> isClientOld [
	"Whether the client speaks HTTP/1.0."

	^ reader isOld
]

{ #category : 'initialization' }
H1ServerConnection >> newReader [

	^ H1RequestReader connection: self transport: transport limits: limits
]

{ #category : 'streams' }
H1ServerConnection >> newStream [

	^ H1ServerStream on: self
]

{ #category : 'streams' }
H1ServerConnection >> openStream [
	"For an answer without a request."

	| stream |
	lastRemoteStreamId := lastRemoteStreamId + 2.
	stream := self newStream.
	self open: stream as: lastRemoteStreamId.
	^ stream
]

{ #category : 'running' }
H1ServerConnection >> openTransport [
	"It is open."

	
]

{ #category : 'running' }
H1ServerConnection >> readPreface [
	"HTTP/1.1 has none."

	
]

{ #category : 'frames' }
H1ServerConnection >> receiveHeaders: aFrame [

	isEstablished := true.
	super receiveHeaders: aFrame.
	reader isLastRequest ifTrue: [ self refuseNewStreams ]
]

{ #category : 'running' }
H1ServerConnection >> receiveNext [

	isRefused ifTrue: [ ^ self waitUntil: [ isEnding ] ].
	[ super receiveNext ]
		on: H1Refusal
		do: [ :error | self refuseWithStatus: error status ]
]

{ #category : 'ending' }
H1ServerConnection >> refuseNewStreams [
	"The answer that is on its way is the last one."

	isDraining := isRefusing := true.
	self endIfDrained
]

{ #category : 'ending' }
H1ServerConnection >> refuseWithStatus: aStatus [
	"The answer to a request that no handler gets, or whose handler gives none. It is the last one."

	| headers |
	headers := aStatus = 431 ifTrue: [ server largeHeadersAnswer ].
	headers ifNil: [
			headers := {
				           (HPACKHeader name: ':status' value: aStatus asString).
				           (HPACKHeader name: 'content-length' value: '0') } ].
	lock critical: [
			isEnding ifTrue: [ ^ self ].
			isEstablished := isRefused := isDraining := isRefusing := true.
			(self currentStream ifNil: [ self openStream ]) interruptWithHeaders: headers trailers: #(  ) ]
]

{ #category : 'streams' }
H1ServerConnection >> reset: aStream because: aFailure [
	"HTTP/1.1 cannot end a request alone. When nothing of the answer has left, there is still one that says what happened. Else the end of the connection has to say it."

	aFailure code = H2ErrorCode noError ifTrue: [
			self refuseNewStreams.
			^ super reset: aStream because: aFailure ].
	aStream hasAnswerLeft ifTrue: [ ^ self breakBecause: aFailure ].
	(self class statusOf: aFailure code) ifNil: [ self breakBecause: aFailure ] ifNotNil: [ :status | self refuseWithStatus: status ]
]

{ #category : 'writing' }
H1ServerConnection >> send: aFrame [
	"What HTTP/2 says about a connection has no form here. But a window that opens lets my reader go on."

	changed signalAll
]

{ #category : 'initialization' }
H1ServerConnection >> startWith: aByteArray since: milliseconds [
	"What the client has sent already, and when it came. It has to ask for something as soon as another client."

	reader startWith: aByteArray.
	openedAt := milliseconds
]

{ #category : 'streams' }
H1ServerConnection >> streamIsOver: aStream ignoring: aBoolean [

	super streamIsOver: aStream ignoring: aBoolean.
	self wakeReader
]

{ #category : 'streams' }
H1ServerConnection >> waitForAnswer [
	"The next request has to wait until the answer to this one has left. Meanwhile I read a little of it, for only so I learn that the client has gone."

	[ self hasRoomForRequest ] whileFalse: [
			reader isFull
				ifTrue: [ self waitUntil: [ self hasRoomForRequest ] ]
				ifFalse: [ reader receiveAhead ] ].
	self waitUntil: [ isRefusing not ]
]

{ #category : 'windows' }
H1ServerConnection >> waitForRoom [
	"Answers how many bytes of the body can come now."

	| stream |
	stream := self currentStream.
	self waitUntil: [ stream isNotNil and: [ stream isClosed not and: [ stream receiveWindow > 0 ] ] ].
	^ stream receiveWindow
]

{ #category : 'running' }
H1ServerConnection >> waitUntil: aBlock [
	"For the process that reads, when it must not read. Does not come back when I end."

	[
		changed
			when: [ isEnding or: aBlock ]
			do: [ true ]
			within: self tick
			ifTimedOut: [ false ] ] whileFalse: [ self checkTimes ].
	isEnding ifTrue: [ H2ConnectionOver signal ]
]

{ #category : 'streams' }
H1ServerConnection >> wakeReader [
	"The process that reads can wait for a change of mine, or for the client. The lock is held."

	changed signalAll.
	transport wakeReader
]

{ #category : 'writing' }
H1ServerConnection >> writeData: aByteArray of: aStream endStream: aBoolean [

	bodies add: aByteArray size.
	aStream writer writeBody: aByteArray.
	aBoolean ifTrue: [ aStream writer writeEnd ].
	isEndTold := aStream writer isEndTold.
	self noteSent: (H2DataFrame streamId: aStream id bytes: aByteArray endStream: aBoolean)
]

{ #category : 'writing' }
H1ServerConnection >> writeHeaders: headers of: aStream endStream: aBoolean [

	aStream isAheadOfRequest ifTrue: [ self refuseNewStreams ].
	aStream writer isStarted
		ifTrue: [ aStream writer writeEndWith: headers ]
		ifFalse: [
				aStream writer
					writeHeaders: headers
					isLast: isRefusing
					withTrailers: aStream hasTrailers
					endStream: aBoolean ].
	isEndTold := aStream writer isEndTold.
	self noteSent: ((H2HeadersFrame streamId: aStream id block: #[  ] endStream: aBoolean)
			 headers: headers;
			 yourself)
]
