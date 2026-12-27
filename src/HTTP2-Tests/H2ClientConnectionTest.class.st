"
I test one H2ClientConnection against a server that sends frame by frame.
"
Class {
	#name : 'H2ClientConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'limits',
		'connection',
		'peer'
	],
	#category : 'HTTP2-Tests-Client',
	#package : 'HTTP2-Tests',
	#tag : 'Client'
}

{ #category : 'helpers' }
H2ClientConnectionTest >> answer: aString on: streamId [

	peer sendHeaders: { (':status' -> '200') } on: streamId endStream: false.
	peer sendData: aString asByteArray on: streamId endStream: true
]

{ #category : 'helpers' }
H2ClientConnectionTest >> assert: aStream failsUnprocessed: aBoolean [

	self should: [ aStream answer ] raise: H2StreamEnded.
	self assert: aStream failure isUnprocessed equals: aBoolean
]

{ #category : 'helpers' }
H2ClientConnectionTest >> assertGatheringEndsAfter: aBlock [
	"The connection ends while a stream gathers. Whoever then writes more than fits in the queue learns it, and does not wait. A refused request can go to another connection."

	| stream failure done |
	limits sendBufferSize: 1000.
	self connect: #(  ).
	stream := connection newStream.
	done := Semaphore new.
	[
		stream sendTogether: [
				stream sendHeaders: self requestHeaders endStream: false.
				aBlock value.
				[ stream write: (ByteArray new: 5000) ]
					on: H2StreamEnded
					do: [ :error | failure := error ] ].
		done signal ] fork.
	self deny: (done waitTimeoutMilliseconds: 3000).
	self assert: failure isUnprocessed.
	self assert: (connection takeRefusedStreams includes: stream)
]

{ #category : 'helpers' }
H2ClientConnectionTest >> assertGoAway: aCode [

	self assert: (H2ErrorCode nameOf: (peer next: H2GoAwayFrame) code) equals: (H2ErrorCode nameOf: aCode).
	self assert: peer waitForEnd
]

{ #category : 'helpers' }
H2ClientConnectionTest >> bodyOf: aStream [

	^ ByteArray streamContents: [ :stream |
			  | bytes count |
			  bytes := ByteArray new: 1000.
			  [ (count := aStream readInto: bytes startingAt: 1 count: 1000) > 0 ] whileTrue: [ stream next: count putAll: bytes ] ]
]

{ #category : 'helpers' }
H2ClientConnectionTest >> connect: associations [
	"The server's settings are in place when this returns."

	connection startAt: Processor userInterruptPriority.
	peer skipClientPreface.
	peer sendSettings: associations.
	[ (peer next: H2SettingsFrame) isAcknowledgment ] whileFalse
]

{ #category : 'helpers' }
H2ClientConnectionTest >> get [
	"A stream whose request is complete."

	^ connection newStream
		  sendHeaders: self requestHeaders endStream: true;
		  yourself
]

{ #category : 'helpers' }
H2ClientConnectionTest >> requestHeaders [

	^ {
		  (HPACKHeader name: ':method' value: 'GET').
		  (HPACKHeader name: ':scheme' value: 'http').
		  (HPACKHeader name: ':path' value: '/').
		  (HPACKHeader name: ':authority' value: 'localhost') }
]

{ #category : 'running' }
H2ClientConnectionTest >> setUp [

	| ends |
	super setUp.
	limits := H2Limits new.
	ends := H2MemoryTransport pair.
	peer := H2RawPeer on: ends first.
	connection := H2ClientConnection on: ends second limits: limits
]

{ #category : 'running' }
H2ClientConnectionTest >> tearDown [

	peer close.
	connection stop.
	super tearDown
]

{ #category : 'tests' }
H2ClientConnectionTest >> testAnswer [

	| stream |
	self connect: #(  ).
	stream := self get.
	self assert: (peer next: H2HeadersFrame) streamId equals: 1.
	self answer: 'Hello' on: 1.
	self assert: stream answer status equals: 200.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray.
	self assert: stream isClosed.
	self assertEmpty: connection streams
]

{ #category : 'tests' }
H2ClientConnectionTest >> testAnswerToHead [

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream beBodyless.
	stream sendHeaders: self requestHeaders endStream: true.
	peer
		sendHeaders: {
				(':status' -> '200').
				('content-length' -> '10') }
		on: 1
		endStream: true.
	self assert: stream atEnd.
	self assert: stream answer contentLength equals: 10
]

{ #category : 'tests' }
H2ClientConnectionTest >> testAnswersInAnotherOrder [

	| one other |
	self connect: #(  ).
	one := self get.
	other := self get.
	self answer: 'other' on: 3.
	self answer: 'one' on: 1.
	self assert: (self bodyOf: one) equals: 'one' asByteArray.
	self assert: (self bodyOf: other) equals: 'other' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testBodyBeforeHeaders [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer sendData: #[ 1 2 ] on: 1 endStream: true.
	self assert: stream failsUnprocessed: false
]

{ #category : 'tests' }
H2ClientConnectionTest >> testCancel [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer next: H2HeadersFrame.
	stream cancel.
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode cancel.
	self assert: stream failsUnprocessed: false.
	self answer: 'late' on: 1.
	self get.
	self assert: (peer next: H2HeadersFrame) streamId equals: 3
]

{ #category : 'tests' }
H2ClientConnectionTest >> testCancelBeforeTheServerKnows [

	| stream |
	self connect: { (H2Settings maximumStreams -> 0) }.
	stream := self get.
	stream cancel.
	self assert: stream failsUnprocessed: true.
	self assert: connection isIdle
]

{ #category : 'tests' }
H2ClientConnectionTest >> testConnectionEndsWhileAStreamGathers [

	self assertGatheringEndsAfter: [ connection stop ]
]

{ #category : 'tests' }
H2ClientConnectionTest >> testDrainEndsAfterACancelledStreamWithoutAPlace [

	| stream |
	self connect: { (H2Settings maximumStreams -> 0) }.
	stream := self get.
	connection drain.
	self deny: connection isEnding.
	stream cancel.
	self assertGoAway: H2ErrorCode noError
]

{ #category : 'tests' }
H2ClientConnectionTest >> testDrainFinishesAStreamThatGathers [

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream sendTogether: [
			stream sendHeaders: self requestHeaders endStream: false.
			connection drain.
			stream finishSending ].
	self answer: 'Hello' on: 1.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray.
	self assertGoAway: H2ErrorCode noError
]

{ #category : 'tests' }
H2ClientConnectionTest >> testDrainFinishesTheStreams [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer next: H2HeadersFrame.
	connection drain.
	self should: [ connection newStream ] raise: H2StreamEnded.
	self answer: 'Hello' on: 1.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray.
	self assertGoAway: H2ErrorCode noError
]

{ #category : 'tests' }
H2ClientConnectionTest >> testGatheringIsNoStall [
	"The server cannot answer what it has not got."

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream timeout: 200.
	stream sendTogether: [
			stream sendHeaders: self requestHeaders endStream: false.
			(Delay forMilliseconds: 500) wait.
			stream finishSending ].
	peer next: H2HeadersFrame.
	self answer: 'Hello' on: 1.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testGatheringIsNotIdle [
	"The connection has a request, although the server does not know it yet."

	| stream |
	limits idleSeconds: 0.2.
	self connect: #(  ).
	stream := connection newStream.
	stream sendTogether: [
			stream sendHeaders: self requestHeaders endStream: false.
			(Delay forMilliseconds: 1000) wait.
			stream finishSending ].
	self assert: (peer next: H2HeadersFrame) streamId equals: 1.
	self answer: 'Hello' on: 1.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testGoAway [

	| streams |
	self connect: { (H2Settings maximumStreams -> 2) }.
	streams := (1 to: 3) collect: [ :each | self get ].
	peer next: H2HeadersFrame.
	peer next: H2HeadersFrame.
	peer send: (H2GoAwayFrame lastStreamId: 1 code: H2ErrorCode noError text: '').
	self assert: streams second failsUnprocessed: true.
	self assert: streams third failsUnprocessed: true.
	self should: [ connection newStream ] raise: H2StreamEnded.
	self answer: 'one' on: 1.
	self assert: (self bodyOf: streams first) equals: 'one' asByteArray.
	self assertGoAway: H2ErrorCode noError.
	self assert: (connection waitUntilOver: 3000)
]

{ #category : 'tests' }
H2ClientConnectionTest >> testInterimAnswersAreDropped [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer sendHeaders: { (':status' -> '103') } on: 1 endStream: false.
	self answer: 'Hello' on: 1.
	self assert: stream answer status equals: 200
]

{ #category : 'tests' }
H2ClientConnectionTest >> testManyProcesses [

	| results done |
	self connect: #(  ).
	results := Array new: 20.
	done := Semaphore new.
	1 to: 20 do: [ :index |
			[
				results at: index put: (self bodyOf: self get).
				done signal ] fork ].
	20 timesRepeat: [
			| id |
			id := (peer next: H2HeadersFrame) streamId.
			self answer: 'Hello' on: id ].
	20 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: results asSet asArray equals: { 'Hello' asByteArray }
]

{ #category : 'tests' }
H2ClientConnectionTest >> testNumbersFollowTheHeaders [
	"The stream that was made first sends its headers last."

	| first second |
	self connect: #(  ).
	first := connection newStream.
	second := self get.
	first sendHeaders: self requestHeaders endStream: true.
	self assert: second id equals: 1.
	self assert: first id equals: 3.
	self assert: (peer next: H2HeadersFrame) streamId equals: 1.
	self assert: (peer next: H2HeadersFrame) streamId equals: 3
]

{ #category : 'tests' }
H2ClientConnectionTest >> testProcessesEnd [

	| before |
	before := Process allSubInstances count: [ :each | (each name beginsWith: 'HTTP/2') and: [ each isTerminated not ] ].
	self connect: #(  ).
	connection stop.
	self assert: (connection waitUntilOver: 3000).
	(Delay forMilliseconds: 50) wait.
	self assert:
		(Process allSubInstances count: [ :each | (each name beginsWith: 'HTTP/2') and: [ each isTerminated not ] ]) <= before
]

{ #category : 'tests' }
H2ClientConnectionTest >> testPushIsAnError [

	self connect: #(  ).
	self get.
	peer
		sendType: 5
		flags: 4
		stream: 1
		payload: #[ 0 0 0 2 130 ].
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ClientConnectionTest >> testRefusedStream [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer next: H2HeadersFrame.
	peer send: (H2ResetFrame streamId: 1 code: H2ErrorCode refusedStream).
	self assert: stream failsUnprocessed: true
]

{ #category : 'tests' }
H2ClientConnectionTest >> testRequestBody [

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream sendHeaders: self requestHeaders endStream: false.
	stream write: #[ 1 2 3 ].
	stream finishSendingWithTrailers: { (HPACKHeader name: 'sum' value: '6') }.
	self assert: peer nextHeaders size equals: 4.
	self assert: (peer next: H2DataFrame) bytes equals: #[ 1 2 3 ].
	self assert: peer nextHeaders equals: { ('sum' -> '6') }
]

{ #category : 'tests' }
H2ClientConnectionTest >> testResetAfterACompleteAnswer [
	"The server does not need the rest of the body (RFC 9113, 8.1). Its answer counts."

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream sendHeaders: self requestHeaders endStream: false.
	peer next: H2HeadersFrame.
	self answer: 'Hello' on: 1.
	peer send: (H2ResetFrame streamId: 1 code: H2ErrorCode noError).
	self should: [ [ stream write: #[ 1 ] ] repeat ] raise: H2StreamEnded.
	self assert: stream answer status equals: 200.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testSendTogetherKeepsTheOrder [
	"The headers of the first stream leave after those of the second, so it has the higher number. A server ends the connection otherwise."

	| first second |
	self connect: #(  ).
	first := connection newStream.
	first sendTogether: [
			first sendHeaders: self requestHeaders endStream: false.
			second := self get.
			first finishSending ].
	self assert: (peer next: H2HeadersFrame) streamId equals: 1.
	self assert: (peer next: H2HeadersFrame) streamId equals: 3.
	self assert: second id equals: 1.
	self assert: first id equals: 3
]

{ #category : 'tests' }
H2ClientConnectionTest >> testSendTogetherMoreThanTheQueue [
	"The stream gets its number when the queue is full, and only once."

	| stream |
	limits sendBufferSize: 1000.
	self connect: #(  ).
	stream := connection newStream.
	stream sendTogether: [
			stream sendHeaders: self requestHeaders endStream: false.
			stream write: (ByteArray new: 5000 withAll: 7).
			stream finishSending ].
	self assert: (peer nextBodyOn: 1) size equals: 5000.
	self answer: 'Hello' on: 1.
	self assert: (self bodyOf: stream) equals: 'Hello' asByteArray.
	self assert: self get id equals: 3
]

{ #category : 'tests' }
H2ClientConnectionTest >> testSendTogetherWithoutAPlace [
	"The headers of the second stream wait for a place, not for the block. So they leave as soon as there is one, before those of the third."

	| second |
	self connect: { (H2Settings maximumStreams -> 1) }.
	self get.
	peer next: H2HeadersFrame.
	second := connection newStream.
	second sendHeaders: self requestHeaders endStream: false.
	second sendTogether: [
			second write: #[ 1 2 3 ].
			peer sendSettings: { (H2Settings maximumStreams -> 5) }.
			self waitUntil: [ second id isNotNil ].
			self get.
			self assert: (peer next: H2HeadersFrame) streamId equals: 3.
			self assert: (peer next: H2HeadersFrame) streamId equals: 5 ]
]

{ #category : 'tests' }
H2ClientConnectionTest >> testServerCannotOpenAStream [

	self connect: #(  ).
	peer sendHeaders: { (':status' -> '200') } on: 2 endStream: true.
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ClientConnectionTest >> testServerLeaves [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer next: H2HeadersFrame.
	peer close.
	self assert: stream failsUnprocessed: false.
	self assert: (connection waitUntilOver: 3000)
]

{ #category : 'tests' }
H2ClientConnectionTest >> testServerLeavesWhileAStreamGathers [

	self assertGatheringEndsAfter: [
			peer send: (H2GoAwayFrame lastStreamId: 0 code: H2ErrorCode noError text: '').
			self waitUntil: [ connection isDraining ] ]
]

{ #category : 'tests' }
H2ClientConnectionTest >> testServerLimitsTheStreams [

	| streams |
	self connect: { (H2Settings maximumStreams -> 2) }.
	streams := (1 to: 3) collect: [ :each | self get ].
	self assert: connection waitingCount equals: 1.
	self answer: 'one' on: 1.
	self assert: (self bodyOf: streams first) equals: 'one' asByteArray.
	self assert: connection waitingCount equals: 0.
	self answer: 'three' on: 5.
	self assert: (self bodyOf: streams third) equals: 'three' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testServerSpeaksHTTP11 [

	connection startAt: Processor userInterruptPriority.
	peer sendBytes: 'HTTP/1.1 400 Bad Request' asByteArray.
	self assert: (connection waitUntilOver: 3000).
	self assert: connection failure code equals: H2ErrorCode http11Required
]

{ #category : 'tests' }
H2ClientConnectionTest >> testSilence [

	| stream |
	self connect: #(  ).
	stream := self get.
	stream timeout: 60.
	self should: [ stream answer ] raise: H2Timeout.
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode cancel
]

{ #category : 'tests' }
H2ClientConnectionTest >> testSilenceWithoutAPlace [
	"The request waits for a place that the server never gives."

	| stream |
	self connect: { (H2Settings maximumStreams -> 0) }.
	stream := self get.
	stream timeout: 60.
	self should: [ stream answer ] raise: H2Timeout.
	self assert: connection waitingCount equals: 0.
	self deny: connection isEnding
]

{ #category : 'tests' }
H2ClientConnectionTest >> testTimeLimit [

	| stream |
	self connect: { (H2Settings maximumStreams -> 0) }.
	stream := self get.
	stream timeLimit: 60.
	self should: [ stream answer ] raise: H2Timeout
]

{ #category : 'tests' }
H2ClientConnectionTest >> testTimeLimitWhileAStreamGathers [
	"The limit counts also while the block takes its time."

	| stream |
	self connect: #(  ).
	stream := connection newStream.
	stream timeLimit: 60.
	stream sendTogether: [
			stream sendHeaders: self requestHeaders endStream: false.
			self waitUntil: [ stream failure isNotNil ].
			self should: [ stream finishSending ] raise: H2Timeout ].
	self assert: self get id equals: 1
]

{ #category : 'tests' }
H2ClientConnectionTest >> testTrailers [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer sendHeaders: { (':status' -> '200') } on: 1 endStream: false.
	peer sendHeaders: { ('sum' -> '0') } on: 1 endStream: true.
	self assert: stream atEnd.
	self assert: stream trailers fields first asAssociation equals: 'sum' -> '0'
]

{ #category : 'tests' }
H2ClientConnectionTest >> testWaitingWhileAnotherIsServed [
	"The server does something all the time, only not yet for the one that waits."

	| first second |
	self connect: { (H2Settings maximumStreams -> 1) }.
	first := self get.
	second := self get.
	second timeout: 300.
	peer sendHeaders: { (':status' -> '200') } on: 1 endStream: false.
	10 timesRepeat: [
			(Delay forMilliseconds: 80) wait.
			peer sendData: #[ 1 ] on: 1 endStream: false ].
	peer sendData: #[ 1 ] on: 1 endStream: true.
	self assert: (self bodyOf: first) size equals: 11.
	self answer: 'Hello' on: 3.
	self assert: (self bodyOf: second) equals: 'Hello' asByteArray
]

{ #category : 'tests' }
H2ClientConnectionTest >> testWaitingWhileOthersEnd [
	"As long as places become free, a request can wait longer than its time for silence."

	| streams |
	self connect: { (H2Settings maximumStreams -> 1) }.
	streams := (1 to: 8) collect: [ :each |
			           self get
				           timeout: 400;
				           yourself ].
	streams withIndexDo: [ :each :index |
			(Delay forMilliseconds: 100) wait.
			self answer: 'Hello' on: index * 2 - 1.
			self assert: (self bodyOf: each) equals: 'Hello' asByteArray ]
]

{ #category : 'tests' }
H2ClientConnectionTest >> testWrongContentLength [

	| stream |
	self connect: #(  ).
	stream := self get.
	peer
		sendHeaders: {
				(':status' -> '200').
				('content-length' -> '10') }
		on: 1
		endStream: false.
	peer sendData: #[ 1 2 ] on: 1 endStream: true.
	self should: [ self bodyOf: stream ] raise: H2StreamEnded.
	self assert: stream failure code equals: H2ErrorCode protocolError.
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode protocolError
]

{ #category : 'helpers' }
H2ClientConnectionTest >> waitUntil: aBlock [
	"For three seconds at most."

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 3000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	self assert: aBlock value
]
