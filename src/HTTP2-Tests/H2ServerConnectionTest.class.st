"
I test one H2ServerConnection against a client that sends frame by frame.
"
Class {
	#name : 'H2ServerConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'limits',
		'server',
		'connection',
		'peer'
	],
	#category : 'HTTP2-Tests-Server',
	#package : 'HTTP2-Tests',
	#tag : 'Server'
}

{ #category : 'helpers' }
H2ServerConnectionTest >> answerHelloOn: aStream [

	aStream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
	aStream write: 'Hello' asByteArray.
	aStream finishSending
]

{ #category : 'helpers' }
H2ServerConnectionTest >> ask: streamId [
	"A request without a body."

	peer sendHeaders: self requestHeaders on: streamId endStream: true
]

{ #category : 'helpers' }
H2ServerConnectionTest >> assertGoAway: aCode [
	"The connection says why, and is then closed."

	self assert: (H2ErrorCode nameOf: (peer next: H2GoAwayFrame) code) equals: (H2ErrorCode nameOf: aCode).
	self assert: peer waitForEnd
]

{ #category : 'helpers' }
H2ServerConnectionTest >> assertHelloOn: streamId [

	self assert: peer nextHeaders equals: { (':status' -> '200') }.
	self assert: (peer nextBodyOn: streamId) equals: 'Hello' asByteArray
]

{ #category : 'helpers' }
H2ServerConnectionTest >> assertReset: aCode on: streamId [

	| frame |
	frame := peer next: H2ResetFrame.
	self assert: (H2ErrorCode nameOf: frame code) equals: (H2ErrorCode nameOf: aCode).
	self assert: frame streamId equals: streamId
]

{ #category : 'helpers' }
H2ServerConnectionTest >> logOf: aBlock [
	"What a log says of an exchange with a secret header and body. The block can change the log."

	| stream log |
	stream := WriteStream on: String new.
	log := H2FrameLog on: stream.
	aBlock value: log.
	self serve: [ :each |
			each atEnd.
			self answerHelloOn: each ].
	connection log: log.
	peer sendHeaders: self requestHeaders , { ('password' -> 'swordfish') } on: 1 endStream: false.
	peer sendData: 'my letter' asByteArray on: 1 endStream: true.
	self assertHelloOn: 1.
	^ stream contents
]

{ #category : 'helpers' }
H2ServerConnectionTest >> post: streamId [
	"A request whose body comes later."

	peer sendHeaders: self requestHeaders on: streamId endStream: false
]

{ #category : 'helpers' }
H2ServerConnectionTest >> prepareServing: aBlock [
	"The connection does not run yet."

	| ends |
	ends := H2MemoryTransport pair.
	server := H2ScriptedServer handler: aBlock.
	peer := H2RawPeer on: ends first.
	connection := H2ServerConnection on: ends second limits: limits.
	connection server: server
]

{ #category : 'helpers' }
H2ServerConnectionTest >> readSlowly: anInteger [
	"The windows are open, and the network takes a little every few milliseconds. Answers how many bytes of so many came."

	| bytes received |
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: anInteger).
			stream finishSending ].
	peer transport capacity: 2000.
	peer sendSettings: { (H2Settings initialWindowSize -> 10000000) }.
	peer send: (H2WindowUpdateFrame streamId: 0 increment: 10000000).
	self ask: 1.
	bytes := ByteArray new: 2000.
	received := 0.
	[ peer transport isOpen and: [ received < anInteger ] ] whileTrue: [
			received := received + (peer transport receiveInto: bytes startingAt: 1).
			(Delay forMilliseconds: 5) wait ].
	^ received min: anInteger
]

{ #category : 'helpers' }
H2ServerConnectionTest >> reasonAfter: aBlock handling: handlerBlock [
	"Why a stream is abandoned, whose handler waits for ever once handlerBlock is over. aBlock ends it. The handler is terminated, as in the comment of H2ServerStream."

	| reason told isUnwound started |
	told := Semaphore new.
	started := Semaphore new.
	isUnwound := Semaphore new.
	self serve: [ :stream |
			| handler |
			handler := Processor activeProcess.
			stream whenAbandoned: [ :failure |
					reason := failure.
					handler terminate.
					told signal ].
			[
				handlerBlock value: stream.
				started signal.
				Semaphore new wait ] ensure: [ isUnwound signal ] ].
	self ask: 1.
	self waitFor: started.
	aBlock cull: (connection streamAt: 1).
	self waitFor: told.
	self waitFor: isUnwound.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ]).
	^ reason
]

{ #category : 'helpers' }
H2ServerConnectionTest >> repeat: aBlock until: conditionBlock [
	"Every few milliseconds, for some seconds at most. Answers whether the condition came true."

	| start |
	start := Time millisecondClockValue.
	[ conditionBlock value or: [ (Time millisecondsSince: start) > 3000 ] ] whileFalse: [
			aBlock value.
			(Delay forMilliseconds: 20) wait ].
	^ conditionBlock value
]

{ #category : 'helpers' }
H2ServerConnectionTest >> requestHeaders [

	^ {
		  (':method' -> 'GET').
		  (':scheme' -> 'http').
		  (':path' -> '/').
		  (':authority' -> 'localhost') }
]

{ #category : 'helpers' }
H2ServerConnectionTest >> sendLargeRequestThen: associations on: streamId [
	"Too many headers, a body, and these headers after it, in one piece as the network gives them."

	| buffer |
	buffer := H2Buffer new.
	(H2HeadersFrame
		 streamId: streamId
		 block: (peer encode: self requestHeaders , { ('large' -> (String new: 900 withAll: $a)) })
		 endStream: false) writeOn: buffer.
	(H2DataFrame streamId: streamId bytes: #[ 1 2 3 ] endStream: false) writeOn: buffer.
	(H2HeadersFrame streamId: streamId block: (peer encode: associations) endStream: true) writeOn: buffer.
	peer sendBytes: buffer contents
]

{ #category : 'helpers' }
H2ServerConnectionTest >> serve: aBlock [
	"The block gets each stream. The settings have been exchanged when this returns."

	self startServing: aBlock.
	self shakeHands
]

{ #category : 'helpers' }
H2ServerConnectionTest >> serveHello [

	self serve: [ :stream | self answerHelloOn: stream ]
]

{ #category : 'helpers' }
H2ServerConnectionTest >> serveLargeAnswersWithWindow: anInteger [
	"Three streams have more to say than any window lets them."

	limits
		stallSeconds: 0.2;
		stallBytes: 5000.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 1000000) ].
	peer sendSettings: { (H2Settings initialWindowSize -> anInteger) }.
	#( 1 3 5 ) do: [ :each | self ask: each ].
	self assert: (self repeat: [ ] until: [ connection streams size = 3 ])
]

{ #category : 'running' }
H2ServerConnectionTest >> setUp [

	super setUp.
	limits := H2Limits new
]

{ #category : 'helpers' }
H2ServerConnectionTest >> shakeHands [
	"The settings have been exchanged when this returns."

	peer sendClientPreface.
	peer sendSettings: #(  ).
	peer next: H2SettingsFrame.
	[ (peer next: H2SettingsFrame) isAcknowledgment ] whileFalse.
	peer send: H2SettingsFrame acknowledgment
]

{ #category : 'helpers' }
H2ServerConnectionTest >> startServing: aBlock [

	self prepareServing: aBlock.
	connection startAt: Processor userInterruptPriority
]

{ #category : 'helpers' }
H2ServerConnectionTest >> status: aString [

	^ { (HPACKHeader name: ':status' value: aString) }
]

{ #category : 'running' }
H2ServerConnectionTest >> tearDown [

	peer ifNotNil: [ peer close ].
	connection ifNotNil: [ connection stop ].
	super tearDown
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testAbandonedAfterTheTimeLimit [

	| reason |
	reason := self reasonAfter: [ :stream | stream timeLimit: 30 ] handling: [ :stream |  ].
	self assert: reason class equals: H2Timeout.
	self assertReset: H2ErrorCode cancel on: 1
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testAbandonedBeforeSomebodyAsks [

	| told |
	told := Semaphore new.
	self serve: [ :stream |
			stream cancel.
			stream whenAbandoned: [ told signal ].
			told wait ].
	self ask: 1.
	self assertReset: H2ErrorCode cancel on: 1.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ])
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testAbandonedByTheClient [

	| reason |
	reason := self
		          reasonAfter: [ peer send: (H2ResetFrame streamId: 1 code: H2ErrorCode cancel) ]
		          handling: [ :stream | stream sendHeaders: (self status: '200') endStream: false ].
	self assert: reason code equals: H2ErrorCode cancel.
	self ask: 3.
	self assert: peer nextHeaders equals: { (':status' -> '200') }
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testAbandonedWhenTheClientLeaves [

	| reason |
	reason := self reasonAfter: [ peer transport close ] handling: [ :stream |  ].
	self assert: reason isNotNil
]

{ #category : 'tests' }
H2ServerConnectionTest >> testAnswer [

	self serveHello.
	self ask: 1.
	self assertHelloOn: 1.
	self ask: 3.
	self assertHelloOn: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testAnswerBeforeTheBodyHasCome [

	self serveHello.
	self post: 1.
	self assertHelloOn: 1.
	self assertReset: H2ErrorCode noError on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testBodyAndTrailers [

	| body trailers |
	body := ByteArray new: 5.
	trailers := nil.
	self serve: [ :stream |
			stream readInto: body startingAt: 1 count: 3.
			stream readInto: body startingAt: 4 count: 9.
			self assert: stream atEnd.
			trailers := stream trailers fields.
			self answerHelloOn: stream ].
	self post: 1.
	peer sendData: #[ 1 2 3 4 5 ] on: 1 endStream: false.
	peer sendHeaders: { ('sum' -> '15') } on: 1 endStream: true.
	self assertHelloOn: 1.
	self assert: body equals: #[ 1 2 3 4 5 ].
	self assert: (trailers collect: [ :each | each asAssociation ] as: Array) equals: { ('sum' -> '15') }
]

{ #category : 'tests' }
H2ServerConnectionTest >> testCancelledHandlersCountAsStreams [
	"CVE-2023-44487"

	| gate |
	gate := Semaphore new.
	limits maximumStreams: 2.
	self serve: [ :stream | gate wait ].
	#( 1 3 ) do: [ :id |
			self ask: id.
			peer send: (H2ResetFrame streamId: id code: H2ErrorCode cancel) ].
	self ask: 5.
	self assertReset: H2ErrorCode refusedStream on: 5.
	self assert: connection runningCount equals: 2.
	gate
		signal;
		signal
]

{ #category : 'tests' }
H2ServerConnectionTest >> testClientLeaves [

	self serve: [ :stream | stream atEnd ].
	self post: 1.
	peer close.
	self assert: (connection waitUntilOver: 3000).
	self assertEmpty: connection streams
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testCompleteAnswerIsNotAbandoned [
	"The handler answers before the body has come. The stream then ends with NO_ERROR, and the handler still works."

	| isAbandoned goOn |
	isAbandoned := false.
	goOn := Semaphore new.
	self serve: [ :stream |
			stream whenAbandoned: [ isAbandoned := true ].
			self answerHelloOn: stream.
			goOn wait ].
	self post: 1.
	self assertHelloOn: 1.
	self assertReset: H2ErrorCode noError on: 1.
	(Delay forMilliseconds: 50) wait.
	self deny: isAbandoned.
	goOn signal
]

{ #category : 'tests' }
H2ServerConnectionTest >> testConnectionOfAnOlderVersion [
	"A new version can be loaded before the connection starts. It has nil for what is new, and speaks HTTP/2 only."

	self prepareServing: [ :stream | self answerHelloOn: stream ].
	connection instVarNamed: #acceptsHTTP11 put: nil.
	connection startAt: Processor userInterruptPriority.
	self shakeHands.
	self deny: connection isOver
]

{ #category : 'tests' }
H2ServerConnectionTest >> testContentLength [

	self serve: [ :stream | stream atEnd ].
	peer sendHeaders: self requestHeaders , { ('content-length' -> '3') } on: 1 endStream: false.
	peer sendData: #[ 1 2 ] on: 1 endStream: true.
	self assertReset: H2ErrorCode protocolError on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testContinue [

	self serve: [ :stream |
			stream atEnd.
			self answerHelloOn: stream ].
	peer sendHeaders: self requestHeaders , { ('expect' -> '100-continue') } on: 1 endStream: false.
	self assert: peer nextHeaders equals: { (':status' -> '100') }.
	peer sendData: #[ 1 ] on: 1 endStream: true.
	self assertHelloOn: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testDataAfterEndOfStream [

	self serve: [ :stream | (Delay forMilliseconds: 200) wait ].
	self ask: 1.
	peer sendData: #[ 1 ] on: 1 endStream: true.
	self assertReset: H2ErrorCode streamClosed on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testDataAfterOurResetIsIgnored [

	self serve: [ :stream |
			stream id = 1
				ifTrue: [ stream cancel ]
				ifFalse: [ self answerHelloOn: stream ] ].
	self post: 1.
	self assertReset: H2ErrorCode cancel on: 1.
	peer sendData: #[ 1 ] on: 1 endStream: false.
	peer sendHeaders: #(  ) on: 1 endStream: true.
	self ask: 3.
	self assertHelloOn: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testDataOnClosedStream [

	self serveHello.
	self ask: 1.
	self assertHelloOn: 1.
	peer sendData: #[ 1 ] on: 1 endStream: true.
	self assertGoAway: H2ErrorCode streamClosed
]

{ #category : 'tests' }
H2ServerConnectionTest >> testDataOnIdleStream [

	self serveHello.
	peer sendData: #[ 1 ] on: 1 endStream: true.
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testDrain [

	| gate last |
	gate := Semaphore new.
	self serve: [ :stream |
			gate wait.
			self answerHelloOn: stream ].
	self ask: 1.
	connection drain.
	self assert: (peer next: H2GoAwayFrame) lastStreamId equals: 16r7FFFFFFF.
	self ask: 3.
	peer send: (peer next: H2PingFrame) asAcknowledgment.
	last := peer next: H2GoAwayFrame.
	self assert: last lastStreamId equals: 3.
	self ask: 5.
	gate
		signal;
		signal.
	self assertHelloOn: 1.
	self assertHelloOn: 3.
	self assertGoAway: H2ErrorCode noError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEmptyDataFitsInNegativeWindow [
	"Before the other side has seen my settings it can send more than they allow. The window is negative then, and an empty DATA frame still ends the stream (RFC 9113, 6.9.1 and 6.9.2)."

	| gate |
	gate := Semaphore new.
	limits streamWindow: 10.
	self startServing: [ :stream | gate wait ].
	peer sendClientPreface.
	peer sendSettings: #(  ).
	self post: 1.
	peer sendData: (ByteArray new: 100) on: 1 endStream: false.
	peer send: H2SettingsFrame acknowledgment.
	peer sendData: #[  ] on: 1 endStream: true.
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	peer next: H2PingFrame.
	self assert: connection streams first unreadSize equals: 100.
	self assert: connection streams first receiveWindow equals: -90.
	gate signal
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEmptyDataFitsInNegativeWindowAfterReset [

	limits streamWindow: 10.
	self startServing: [ :stream | stream cancel ].
	peer sendClientPreface.
	peer sendSettings: #(  ).
	self post: 1.
	self assertReset: H2ErrorCode cancel on: 1.
	peer sendData: (ByteArray new: 100) on: 1 endStream: false.
	peer send: H2SettingsFrame acknowledgment.
	peer sendData: #[  ] on: 1 endStream: true.
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	peer next: H2PingFrame.
	self deny: connection isEnding
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEmptyFrames [
	"CVE-2019-9518"

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serve: [ :stream | stream atEnd ].
	self post: 1.
	20 timesRepeat: [ peer sendData: #[  ] on: 1 endStream: false ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEndlessDataAfterOurReset [
	"The other side may not know of the reset yet, but its window was not larger than this."

	self serve: [ :stream | stream cancel ].
	self post: 1.
	self assertReset: H2ErrorCode cancel on: 1.
	17 timesRepeat: [ peer sendData: (ByteArray new: 16384) on: 1 endStream: false ].
	self assertGoAway: H2ErrorCode flowControlError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEndlessHeadersCount [
	"CVE-2024-27316"

	limits maximumContinuations: 10.
	self serveHello.
	peer
		sendType: 1
		flags: 1
		stream: 1
		payload: #[  ].
	10 timesRepeat: [
			peer
				sendType: 9
				flags: 0
				stream: 1
				payload: #[  ] ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEndlessHeadersSize [
	"CVE-2024-27316"

	limits maximumHeaderListSize: 4096.
	self serveHello.
	peer
		sendType: 1
		flags: 1
		stream: 1
		payload: #[  ].
	peer
		sendType: 9
		flags: 0
		stream: 1
		payload: (ByteArray new: 16384).
	peer
		sendType: 9
		flags: 0
		stream: 1
		payload: #[ 0 ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testEvenStreamNumber [

	self serveHello.
	self ask: 2.
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testFirstFrameIsSettings [

	self startServing: [ :stream | stream cancel ].
	peer sendClientPreface.
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testFrameTooLarge [

	self serveHello.
	peer
		sendType: 0
		flags: 0
		stream: 1
		size: 16385
		payload: #[  ].
	self assertGoAway: H2ErrorCode frameSizeError
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testHandlerThatFailsIsNotAbandoned [
	"The server resets the stream of a handler that ends without a whole answer. Nobody has to stop that handler."

	| isAbandoned |
	isAbandoned := false.
	self serve: [ :stream |
			stream whenAbandoned: [ isAbandoned := true ].
			stream endUnfinished ].
	self ask: 1.
	self assertReset: H2ErrorCode internalError on: 1.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ]).
	(Delay forMilliseconds: 50) wait.
	self deny: isAbandoned
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testHandlerThatIsOverIsNotAbandoned [
	"The client cancels while the handler, whose work is done, waits for the lock to say so."

	| isAbandoned handled stream |
	isAbandoned := false.
	handled := Semaphore new.
	self serve: [ :each |
			stream := each.
			each whenAbandoned: [ isAbandoned := true ].
			handled wait ].
	self ask: 1.
	self assert: (self repeat: [ ] until: [ stream isNotNil ]).
	connection lock critical: [
			handled signal.
			(Delay forMilliseconds: 50) wait.
			stream cancel ].
	self assertReset: H2ErrorCode cancel on: 1.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ]).
	(Delay forMilliseconds: 50) wait.
	self deny: isAbandoned
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHandlersRunAtTheSameTime [

	| gate |
	gate := Semaphore new.
	self serve: [ :stream |
			stream id = 1 ifTrue: [ gate wait ].
			self answerHelloOn: stream ].
	self
		ask: 1;
		ask: 3.
	self assertHelloOn: 3.
	gate signal.
	self assertHelloOn: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHeadersInPieces [

	| block |
	self serveHello.
	block := peer encode: self requestHeaders.
	peer
		sendType: 1
		flags: 1
		stream: 1
		payload: (block first: 2).
	peer
		sendType: 9
		flags: 0
		stream: 1
		payload: #[  ].
	peer
		sendType: 9
		flags: 4
		stream: 1
		payload: (block allButFirst: 2).
	self assertHelloOn: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHeadersThatDoNotEndInTime [

	limits transferSeconds: 0.05.
	self serveHello.
	peer
		sendType: 1
		flags: 1
		stream: 1
		payload: #[ 130 ].
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHeadersTooLarge [
	"Only the stream ends, and the tables of both sides still agree."

	limits maximumHeaderListSize: 1000.
	self serveHello.
	peer sendHeaders: self requestHeaders , { ('large' -> (String new: 900 withAll: $a)) } on: 1 endStream: true.
	self assertReset: H2ErrorCode enhanceYourCalm on: 1.
	self ask: 3.
	self assertHelloOn: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHeadersTooLargeBeforeTheRest [
	"The rest of the request is here before the answer has left. Its trailers are no request of their own."

	| handled |
	limits maximumHeaderListSize: 1000.
	handled := 0.
	self startServing: [ :stream |
			handled := handled + 1.
			self answerHelloOn: stream ].
	server largeHeadersAnswer: (self status: '431').
	self shakeHands.
	connection lock critical: [ self sendLargeRequestThen: { ('x-sum' -> '6') } on: 1 ].
	self assert: peer nextHeaders equals: { (':status' -> '431') }.
	self sendLargeRequestThen: self requestHeaders on: 3.
	self assert: (self repeat: [ ] until: [ connection streams isEmpty ]).
	self assert: handled equals: 0.
	self ask: 5.
	self assert: (self repeat: [ ] until: [ handled = 1 ])
]

{ #category : 'tests' }
H2ServerConnectionTest >> testHeadersTooLargeGetAnAnswer [
	"No handler runs, and the rest of the request is ignored."

	limits maximumHeaderListSize: 1000.
	self startServing: [ :stream | self answerHelloOn: stream ].
	server largeHeadersAnswer: (self status: '431').
	self shakeHands.
	peer sendHeaders: self requestHeaders , { ('large' -> (String new: 900 withAll: $a)) } on: 1 endStream: true.
	self assert: peer nextHeaders equals: { (':status' -> '431') }.
	peer sendHeaders: self requestHeaders , { ('large' -> (String new: 900 withAll: $a)) } on: 3 endStream: false.
	self assert: peer nextHeaders equals: { (':status' -> '431') }.
	self assertReset: H2ErrorCode noError on: 3.
	peer sendData: #[ 1 2 3 ] on: 3 endStream: true.
	self ask: 5.
	self assertHelloOn: 5
]

{ #category : 'tests' }
H2ServerConnectionTest >> testIdleConnectionEnds [

	limits idleSeconds: 0.05.
	self serveHello.
	self assertGoAway: H2ErrorCode noError
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptACompleteAnswer [

	| interrupted |
	interrupted := Semaphore new.
	self serve: [ :stream |
			self answerHelloOn: stream.
			stream interruptWithHeaders: (self status: '504') trailers: #(  ).
			interrupted signal ].
	self ask: 1.
	self assertHelloOn: 1.
	self waitFor: interrupted
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptACompleteAnswerThatIsGathered [
	"It has only to leave, and does not wait for the end of the block."

	| goOn |
	goOn := Semaphore new.
	self serve: [ :stream |
			stream sendTogether: [
					self answerHelloOn: stream.
					stream interruptWithHeaders: (self status: '504') trailers: #(  ).
					goOn wait ] ].
	self ask: 1.
	self assertHelloOn: 1.
	goOn signal
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptAWriteThatWaits [
	"The network takes nothing more, so the headers of the second answer wait while its queue is full. The handler that waits for room must hear of the end."

	| failure second |
	limits sendBufferSize: 1000.
	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			[ stream write: (ByteArray new: 5000) ]
				on: H2StreamEnded
				do: [ :error | failure := error messageText ] ].
	peer transport capacity: 100.
	self ask: 1.
	self waitForFullQueueOn: 1.
	self ask: 3.
	self waitForFullQueueOn: 3.
	second := connection streamAt: 3.
	self deny: second hasAnswerLeft.
	second interruptWithHeaders: (self status: '504') trailers: #(  ).
	self assert: (self repeat: [ ] until: [ connection runningCount = 1 ]).
	self assert: failure equals: 'The answer was interrupted'.
	peer transport capacity: 1000000.
	self assert: peer nextHeaders equals: { (':status' -> '200') }.
	self assert: peer nextHeaders equals: { (':status' -> '504') }
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptAfterTheHeaders [

	| frame |
	self
		reasonAfter: [ :stream |
				self assert: peer nextHeaders equals: { (':status' -> '200') }.
				self assert: (peer next: H2DataFrame) bytes equals: #[ 1 2 3 ].
				stream interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x-late' value: 'yes') } ]
		handling: [ :stream |
				stream sendHeaders: (self status: '200') endStream: false.
				stream write: #[ 1 2 3 ] ].
	frame := peer next: H2HeadersFrame.
	self assert: frame isEndOfStream.
	self assert: (peer headersIn: frame) equals: { ('x-late' -> 'yes') }
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptAnAnswerWithALength [
	"With less than its content-length, the answer breaks a rule (RFC 9113, 8.1.1)."

	self
		reasonAfter: [ :stream |
				self assert: (peer next: H2DataFrame) bytes equals: #[ 1 2 3 ].
				stream interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x-late' value: 'yes') } ]
		handling: [ :stream |
				stream sendHeaders: (self status: '200') , { (HPACKHeader name: 'content-length' value: '10') } endStream: false.
				stream write: #[ 1 2 3 ] ].
	self assertReset: H2ErrorCode cancel on: 1
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptBeforeTheAnswer [

	| reason |
	reason := self
		          reasonAfter: [ :stream |
		          stream interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x-late' value: 'yes') } ]
		          handling: [ :stream |  ].
	self assert: reason messageText equals: 'The answer was interrupted'.
	self assert: peer nextHeaders equals: { (':status' -> '504') }
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptInTheMiddleOfTheBody [
	"Trailers after half a body would look like a whole answer."

	limits sendBufferSize: 1000.
	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			stream write: (ByteArray new: 100000) ].
	self ask: 1.
	self assert: peer nextHeaders equals: { (':status' -> '200') }.
	self assert: (self repeat: [ ] until: [ (connection streamAt: 1) sendWindow = 0 ]).
	(connection streamAt: 1) interruptWithHeaders: (self status: '504') trailers: #(  ).
	self assertReset: H2ErrorCode cancel on: 1.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ])
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptWhileTheAnswerIsGathered [
	"Nothing of it has left, so the client gets the other answer. The handler then hears it."

	| gathered goOn failure |
	gathered := Semaphore new.
	goOn := Semaphore new.
	self serve: [ :stream |
			stream whenAbandoned: [ goOn signal ].
			[
				stream sendTogether: [
						stream sendHeaders: (self status: '200') endStream: false.
						stream write: #[ 1 2 3 ].
						gathered signal.
						goOn wait.
						stream finishSending ] ]
				on: H2StreamEnded
				do: [ :error | failure := error messageText ] ].
	self ask: 1.
	self waitFor: gathered.
	(connection streamAt: 1) interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x-late' value: 'yes') }.
	self assert: peer nextHeaders equals: { (':status' -> '504') }.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ]).
	self assert: failure equals: 'The answer was interrupted'
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testInterruptWithoutTrailers [
	"An end without an error would make a part of the body look like all of it."

	self
		reasonAfter: [ :stream |
				self assert: peer nextHeaders equals: { (':status' -> '200') }.
				self assert: (peer next: H2DataFrame) bytes equals: #[ 1 2 3 ].
				stream interruptWithHeaders: (self status: '504') trailers: #(  ) ]
		handling: [ :stream |
				stream sendHeaders: (self status: '200') endStream: false.
				stream write: #[ 1 2 3 ] ].
	self assertReset: H2ErrorCode cancel on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testLogShowsNoSecrets [

	| text |
	text := self logOf: [ :log |  ].
	self assert: (text includesSubstring: '<- HEADERS stream 1').
	self assert: (text includesSubstring: '-> DATA stream 1, 5 bytes, end of stream').
	self deny: (text includesSubstring: 'password').
	self deny: (text includesSubstring: 'swordfish').
	self deny: (text includesSubstring: 'my letter').
	self deny: (text includesSubstring: 'Hello')
]

{ #category : 'tests' }
H2ServerConnectionTest >> testLogShowsWhatIsAskedFor [

	| text |
	text := self logOf: [ :log |
			        log
				        showHeaders;
				        showBodies ].
	self assert: (text includesSubstring: 'password: swordfish').
	self assert: (text includesSubstring: 'my letter').
	self assert: (text includesSubstring: 'Hello')
]

{ #category : 'tests' }
H2ServerConnectionTest >> testMalformedRequestEndsItsStream [

	self serveHello.
	peer sendHeaders: { (':method' -> 'GET') } on: 1 endStream: true.
	self assertReset: H2ErrorCode protocolError on: 1.
	self ask: 3.
	self assertHelloOn: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testManyHeadersAfterOurReset [

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serve: [ :stream | stream cancel ].
	self post: 1.
	self assertReset: H2ErrorCode cancel on: 1.
	20 timesRepeat: [ peer sendHeaders: #(  ) on: 1 endStream: false ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testManyPings [
	"CVE-2019-9512"

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serveHello.
	20 timesRepeat: [ peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]) ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testManyPriorities [
	"CVE-2019-9513"

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serveHello.
	20 timesRepeat: [
			peer
				sendType: 2
				flags: 0
				stream: 1
				payload: #[ 0 0 0 3 16 ] ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testManySettingsInOneFrame [
	"CVE-2020-11080. Each entry can move the windows of all streams."

	self serveHello.
	peer sendSettings: ((1 to: 2700) collect: [ :each | H2Settings initialWindowSize -> (65534 + (each \\ 2)) ]).
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testManyUnknownFrames [

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serveHello.
	20 timesRepeat: [
			peer
				sendType: 42
				flags: 0
				stream: 0
				payload: #[ 1 ] ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testMaximumStreams [

	| gate |
	gate := Semaphore new.
	limits maximumStreams: 2.
	self serve: [ :stream |
			gate wait.
			self answerHelloOn: stream ].
	self
		ask: 1;
		ask: 3;
		ask: 5.
	self assertReset: H2ErrorCode refusedStream on: 5.
	gate signal.
	self assertHelloOn: 1.
	gate signal.
	self assertHelloOn: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testNoSettingsInTime [

	limits handshakeSeconds: 0.05.
	self startServing: [ :stream | stream cancel ].
	self assertGoAway: H2ErrorCode settingsTimeout
]

{ #category : 'tests' }
H2ServerConnectionTest >> testNobodyReads [
	"The windows are open, but the network takes nothing any more."

	limits stallSeconds: 0.1.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 1000000) ].
	peer transport capacity: 2000.
	peer sendSettings: { (H2Settings initialWindowSize -> 10000000) }.
	peer send: (H2WindowUpdateFrame streamId: 0 increment: 10000000).
	self ask: 1.
	self assert: (connection waitUntilOver: 5000)
]

{ #category : 'tests' }
H2ServerConnectionTest >> testOtherFrameInsideHeaders [

	self serveHello.
	peer
		sendType: 1
		flags: 1
		stream: 1
		payload: #[ 130 ].
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testOurWindowIsALimit [

	self serve: [ :stream | (Delay forMilliseconds: 500) wait ].
	limits streamWindow: 70000.
	self post: 1.
	5 timesRepeat: [ peer sendData: (ByteArray new: 16000) on: 1 endStream: false ].
	self assertReset: H2ErrorCode flowControlError on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testOurWindowOpensWhenSomebodyReads [

	| gate |
	gate := Semaphore new.
	limits streamWindow: 70000.
	self serve: [ :stream |
			gate wait.
			stream readInto: (ByteArray new: 40000) startingAt: 1 count: 40000 ].
	self post: 1.
	4 timesRepeat: [ peer sendData: (ByteArray new: 16000) on: 1 endStream: false ].
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	self assert: peer next class equals: H2PingFrame.
	self assert: connection streams first unreadSize equals: 64000.
	gate signal.
	self assert: (peer next: H2WindowUpdateFrame) increment equals: 40000
]

{ #category : 'tests' }
H2ServerConnectionTest >> testPaddedData [

	| body |
	body := ByteArray new: 3.
	self serve: [ :stream |
			stream readInto: body startingAt: 1 count: 3.
			self answerHelloOn: stream ].
	self post: 1.
	peer
		sendType: 0
		flags: 9
		stream: 1
		payload: #[ 2 7 8 9 0 0 ].
	self assertHelloOn: 1.
	self assert: body equals: #[ 7 8 9 ]
]

{ #category : 'tests' }
H2ServerConnectionTest >> testPeerThatDoesNotAnswer [

	limits
		keepAliveSeconds: 0.05;
		keepAliveAnswerSeconds: 0.05.
	self serve: [ :stream | (Delay forMilliseconds: 500) wait ].
	self ask: 1.
	self deny: (peer next: H2PingFrame) isAcknowledgment.
	self assert: peer waitForEnd
]

{ #category : 'tests' }
H2ServerConnectionTest >> testPing [

	| answer |
	self serveHello.
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	answer := peer next: H2PingFrame.
	self assert: answer isAcknowledgment.
	self assert: answer payload equals: #[ 1 2 3 4 5 6 7 8 ]
]

{ #category : 'tests' }
H2ServerConnectionTest >> testPingsForWhatWasSent [
	"Who measures the network with a PING for each DATA frame can go on for ever, and who sends more cannot."

	limits
		nuisances: 5;
		nuisancesPerSecond: 0.
	self serveHello.
	1 to: 99 by: 2 do: [ :each |
			self ask: each.
			self assertHelloOn: each.
			peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
			self assert: (peer next: H2PingFrame) isAcknowledgment ].
	self deny: connection isEnding.
	"The connection may be over before the last of them is sent."
	[ 200 timesRepeat: [ peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]) ] ]
		on: H2TransportError
		do: [ :error | error return ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testRapidReset [
	"CVE-2023-44487. The first SETTINGS counts too."

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serveHello.
	1 to: 39 by: 2 do: [ :id |
			self ask: id.
			peer send: (H2ResetFrame streamId: id code: H2ErrorCode cancel) ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testReaderFailsWhenTheStreamIsReset [

	| failure done |
	done := Semaphore new.
	self serve: [ :stream |
			[ stream atEnd ]
				on: H2StreamEnded
				do: [ :error |
						failure := error.
						done signal ] ].
	self post: 1.
	peer send: (H2ResetFrame streamId: 1 code: H2ErrorCode cancel).
	self deny: (done waitTimeoutSeconds: 5).
	self assert: failure code equals: H2ErrorCode cancel
]

{ #category : 'tests' }
H2ServerConnectionTest >> testRecentFrames [

	self serveHello.
	self ask: 1.
	self assertHelloOn: 1.
	self
		assert: (connection recentFrames select: [ :each | each streamId = 1 ] thenCollect: [ :each | each typeName ])
		equals: #( 'HEADERS' 'HEADERS' 'DATA' )
]

{ #category : 'tests - abandoned' }
H2ServerConnectionTest >> testSendAfterAnInterruption [

	| failure |
	self serve: [ :stream |
			stream interruptWithHeaders: (self status: '504') trailers: #(  ).
			[ self answerHelloOn: stream ]
				on: H2StreamEnded
				do: [ :error | failure := error messageText ] ].
	self ask: 1.
	self assert: peer nextHeaders equals: { (':status' -> '504') }.
	self assert: (self repeat: [ ] until: [ connection runningCount = 0 ]).
	self assert: failure equals: 'The answer was interrupted'
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSendTogether [
	"Nothing goes out before the end of the block, and the end needs no frame of its own."

	| frame waiting |
	waiting := nil.
	self serve: [ :stream |
			stream sendTogether: [
					stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
					stream write: 'Hello' asByteArray.
					(Delay forMilliseconds: 50) wait.
					waiting := stream unsentSize.
					stream finishSending ] ].
	self ask: 1.
	self assert: peer nextHeaders equals: { (':status' -> '200') }.
	frame := peer next: H2DataFrame.
	self assert: frame bytes equals: 'Hello' asByteArray.
	self assert: frame isEndOfStream.
	self assert: waiting equals: 5
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSendTogetherIsNoStall [
	"The client waits for the handler, and not the other way round."

	limits stallSeconds: 0.05.
	self serve: [ :stream |
			stream sendTogether: [
					stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
					stream write: 'Hel' asByteArray.
					(Delay forMilliseconds: 300) wait.
					stream write: 'lo' asByteArray.
					stream finishSending ] ].
	self ask: 1.
	self assertHelloOn: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSendTogetherMoreThanTheQueue [
	"The handler must not wait for room that nobody makes."

	limits sendBufferSize: 1000.
	self serve: [ :stream |
			stream sendTogether: [
					stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
					stream write: (ByteArray new: 100000 withAll: 7).
					stream finishSending ] ].
	self ask: 1.
	self assert: peer nextHeaders equals: { (':status' -> '200') }.
	self assert: (peer nextBodyOn: 1) equals: (ByteArray new: 100000 withAll: 7)
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSettingsAreTheLimits [

	| settings |
	self startServing: [ :stream | stream cancel ].
	peer sendClientPreface.
	settings := peer next.
	self assert: settings entries equals: {
			(3 -> 100).
			(4 -> 262144).
			(6 -> 65536) }
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSettingsInTheirOrder [
	"The last value of a frame counts, and moves the window of an open stream once."

	self serve: [ :stream | stream atEnd ].
	self post: 1.
	peer sendSettings: {
			(H2Settings initialWindowSize -> 0).
			(H2Settings initialWindowSize -> 100000).
			(H2Settings initialWindowSize -> 5) }.
	self assert: (peer next: H2SettingsFrame) isAcknowledgment.
	self assert: connection streams first sendWindow equals: 5
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSlowFrame [

	limits transferSeconds: 0.05.
	self serveHello.
	peer sendBytes: #[ 0 0 8 6 0 ].
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSlowReaderIsNotAway [
	"A client that reads all the time says nothing meanwhile, and gets a PING only behind what was sent before."

	limits
		keepAliveSeconds: 0.1;
		keepAliveAnswerSeconds: 0.1.
	self assert: (self readSlowly: 300000) equals: 300000
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSlowReaderIsNotStalled [
	"The time counts from the last bytes that were taken."

	limits stallSeconds: 0.15.
	self assert: (self readSlowly: 300000) equals: 300000
]

{ #category : 'tests' }
H2ServerConnectionTest >> testSmallStepsThatAreEnough [
	"The same windows, but the client takes enough in each time. The streams share what the connection takes."

	| start |
	self serveLargeAnswersWithWindow: 10000000.
	start := Time millisecondClockValue.
	self assert:
		(self repeat: [ peer send: (H2WindowUpdateFrame streamId: 0 increment: 2000) ] until: [ (Time millisecondsSince: start) > 1000 ]).
	self assert: connection streams size equals: 3
]

{ #category : 'tests' }
H2ServerConnectionTest >> testStalledStream [

	limits stallSeconds: 0.05.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 1000) ].
	peer sendSettings: { (H2Settings initialWindowSize -> 10) }.
	self ask: 1.
	self assertReset: H2ErrorCode cancel on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testStop [

	self serve: [ :stream | (Delay forMilliseconds: 500) wait ].
	self ask: 1.
	peer send: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]).
	peer next: H2PingFrame.
	connection stop.
	self assertGoAway: H2ErrorCode noError.
	self assert: (connection waitUntilOver: 3000).
	self assertEmpty: connection streams.
	self assert: server ended asArray equals: { connection }
]

{ #category : 'tests' }
H2ServerConnectionTest >> testStreamNumbers [

	self serveHello.
	self ask: 5.
	self ask: 3.
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTinyStepsOfTheNetwork [
	"The windows are open, but the client reads a byte now and then."

	self serveLargeAnswersWithWindow: 10000000.
	peer transport capacity: 100.
	peer send: (H2WindowUpdateFrame streamId: 0 increment: 10000000).
	self assert: (self repeat: [ peer transport receiveInto: (ByteArray new: 1) startingAt: 1 ] until: [ connection isEnding ])
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTinyStepsOfTheSettings [

	| window |
	window := 10.
	self serveLargeAnswersWithWindow: window.
	self assert: (self
			 repeat: [
					 window := 19 - window.
					 peer sendSettings: { (H2Settings initialWindowSize -> window) } ]
			 until: [ connection streams isEmpty ])
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTinyStepsOfTheSharedWindow [
	"A byte now and then must not keep the answers of all streams in memory."

	self serveLargeAnswersWithWindow: 10000000.
	self assert: (self repeat: [ peer send: (H2WindowUpdateFrame streamId: 0 increment: 1) ] until: [ connection streams isEmpty ])
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTinyStepsOfTheWindows [

	self serveLargeAnswersWithWindow: 10.
	self assert: (self
			 repeat: [ #( 1 3 5 ) do: [ :each | peer send: (H2WindowUpdateFrame streamId: each increment: 1) ] ]
			 until: [ connection streams isEmpty ])
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTinyWindows [
	"CVE-2019-9511"

	limits
		smallFrames: 10;
		smallFramesPerSecond: 0.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 1000) ].
	peer sendSettings: { (H2Settings initialWindowSize -> 0) }.
	self ask: 1.
	10 timesRepeat: [
			peer send: (H2WindowUpdateFrame streamId: 1 increment: 1).
			peer next: H2DataFrame ].
	peer send: (H2WindowUpdateFrame streamId: 1 increment: 1).
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testTrailersThatDoNotEnd [

	self serve: [ :stream | stream atEnd ].
	self post: 1.
	peer sendHeaders: { ('sum' -> '15') } on: 1 endStream: false.
	self assertReset: H2ErrorCode protocolError on: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testUnknownFrameIsIgnored [

	self serveHello.
	peer
		sendType: 42
		flags: 255
		stream: 7
		payload: #[ 1 2 3 ].
	self ask: 1.
	self assertHelloOn: 1
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWindowOfTheConnection [
	"Of 65535 bytes, however large the window of the stream is."

	| received |
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 70000).
			stream finishSending ].
	peer sendSettings: { (H2Settings initialWindowSize -> 1000000) }.
	self ask: 1.
	received := 0.
	[ received < 65535 ] whileTrue: [ received := received + (peer next: H2DataFrame) payloadSize ].
	self assert: received equals: 65535.
	self assert: connection sendWindow equals: 0.
	peer send: (H2WindowUpdateFrame streamId: 0 increment: 100000).
	self assert: (peer nextBodyOn: 1) size equals: 70000 - 65535
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWindowOfTheStream [

	| written |
	written := 0.
	limits sendBufferSize: 100.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			10 timesRepeat: [
					stream write: (ByteArray new: 100).
					written := written + 100 ].
			stream finishSending ].
	peer sendSettings: { (H2Settings initialWindowSize -> 150) }.
	self ask: 1.
	self assert: (peer next: H2DataFrame) payloadSize equals: 100.
	self assert: (peer next: H2DataFrame) payloadSize equals: 50.
	(Delay forMilliseconds: 50) wait.
	self assert: written equals: 200.
	peer sendSettings: { (H2Settings initialWindowSize -> 1000) }.
	self assert: (peer nextBodyOn: 1) size equals: 850
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWindowTooLarge [

	self serveHello.
	peer send: (H2WindowUpdateFrame streamId: 0 increment: 16r7FFFFFFF).
	self assertGoAway: H2ErrorCode flowControlError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWindowUpdatesForWhatWasSent [
	"Who reads what we send can open the windows again as often as needed."

	limits
		nuisances: 5;
		nuisancesPerSecond: 0.
	self serve: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: (ByteArray new: 100).
			stream finishSending ].
	peer sendSettings: { (H2Settings initialWindowSize -> 0) }.
	self ask: 1.
	100 timesRepeat: [
			peer send: (H2WindowUpdateFrame streamId: 0 increment: 1).
			peer send: (H2WindowUpdateFrame streamId: 1 increment: 1).
			self assert: (peer next: H2DataFrame) payloadSize equals: 1 ].
	self deny: connection isEnding
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWindowUpdatesWithoutEnd [

	limits
		nuisances: 20;
		nuisancesPerSecond: 0.
	self serveHello.
	20 + H2Connection windowUpdatesPerFrame timesRepeat: [ peer send: (H2WindowUpdateFrame streamId: 0 increment: 1) ].
	self assertGoAway: H2ErrorCode enhanceYourCalm
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWrongBlock [

	self serveHello.
	peer
		sendType: 1
		flags: 5
		stream: 1
		payload: #[ 128 ].
	self assertGoAway: H2ErrorCode compressionError
]

{ #category : 'tests' }
H2ServerConnectionTest >> testWrongPreface [
	"The server has not said that a client may speak HTTP/1.1."

	self startServing: [ :stream | stream cancel ].
	peer sendBytes: 'GET / HTTP/1.1' asByteArray.
	self assertGoAway: H2ErrorCode protocolError
]

{ #category : 'helpers' }
H2ServerConnectionTest >> waitFor: aSemaphore [

	self deny: (aSemaphore waitTimeoutSeconds: 5)
]

{ #category : 'helpers' }
H2ServerConnectionTest >> waitForFullQueueOn: streamId [

	self assert: (self
			 repeat: [ ]
			 until: [ connection streams anySatisfy: [ :each | each id = streamId and: [ each unsentSize = limits sendBufferSize ] ] ])
]
