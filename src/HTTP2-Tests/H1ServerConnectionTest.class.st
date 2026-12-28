"
I test the connection of a server with a client that speaks HTTP/1.1. The client sends text, right or wrong, and I compare all that comes back.
"
Class {
	#name : 'H1ServerConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'limits',
		'server',
		'connection',
		'transport',
		'seen'
	],
	#category : 'HTTP2-Tests-Server',
	#package : 'HTTP2-Tests',
	#tag : 'Server'
}

{ #category : 'helpers' }
H1ServerConnectionTest >> answer: aString on: aStream [

	aStream sendTogether: [
			aStream
				sendHeaders: {
						(HPACKHeader name: ':status' value: '200').
						(HPACKHeader name: 'content-length' value: aString size asString) }
				endStream: false.
			aStream write: aString asByteArray.
			aStream finishSending ]
]

{ #category : 'helpers' }
H1ServerConnectionTest >> assertAnswer: aString [
	"These are the next bytes. The connection can go on."

	| expected |
	expected := (self text: aString) asString.
	self assert: (self receive: expected size) equals: expected
]

{ #category : 'helpers' }
H1ServerConnectionTest >> assertLastAnswer: aString [
	"These are the next bytes, and then the server ends the connection."

	self assert: (self receive: 100000) equals: (self text: aString) asString.
	self deny: transport isOpen
]

{ #category : 'helpers' }
H1ServerConnectionTest >> assertRefused: aStatus after: aString [
	"The request gets this status, no handler sees it, and nothing is read after it."

	self serveEcho.
	self send: aString , 'GET /smuggled HTTP/1.1|Host: a||'.
	self assert: ((self receive: 100000) beginsWith: 'HTTP/1.1 ' , aStatus asString , ' ') description: aString.
	self deny: transport isOpen.
	self assertEmpty: seen
]

{ #category : 'helpers' }
H1ServerConnectionTest >> bodyOf: aStream [

	^ String streamContents: [ :out |
			  | bytes |
			  bytes := ByteArray new: 1000.
			  [ aStream atEnd ] whileFalse: [
					  | count |
					  count := aStream readInto: bytes startingAt: 1 count: 1000.
					  out nextPutAll: (bytes first: count) asString ] ]
]

{ #category : 'helpers' }
H1ServerConnectionTest >> receive: count [
	"So many bytes as text, or fewer when the server ends the connection before or some seconds go by."

	| bytes size start |
	bytes := ByteArray new: count.
	size := 0.
	start := Time millisecondClockValue.
	[ size < count and: [ (Time millisecondsSince: start) < 3000 ] ] whileTrue: [
			| received |
			received := transport receiveInto: bytes startingAt: size + 1.
			size := size + received.
			received = 0 ifTrue: [
					transport isOpen ifFalse: [ ^ (bytes first: size) asString ].
					transport waitForInput: 20 ] ].
	^ (bytes first: size) asString
]

{ #category : 'helpers' }
H1ServerConnectionTest >> send: aString [

	| bytes |
	bytes := self text: aString.
	transport send: bytes count: bytes size within: 5
]

{ #category : 'helpers' }
H1ServerConnectionTest >> serve: aBlock [
	"The block gets each stream."

	| ends |
	ends := H2MemoryTransport pair.
	server := H2ScriptedServer handler: aBlock.
	transport := ends first.
	connection := H2ServerConnection on: ends second limits: limits.
	connection
		server: server;
		acceptHTTP11;
		startAt: Processor userInterruptPriority
]

{ #category : 'helpers' }
H1ServerConnectionTest >> serveEcho [
	"The answer says what the server has understood: the method, the path and the body."

	self serve: [ :stream |
			| body |
			seen add: stream request.
			body := self bodyOf: stream.
			self answer: stream request method , ' ' , stream request path , ' ' , body on: stream ]
]

{ #category : 'helpers' }
H1ServerConnectionTest >> serveHello [

	self serve: [ :stream | self answer: 'Hello' on: stream ]
]

{ #category : 'running' }
H1ServerConnectionTest >> setUp [

	super setUp.
	limits := H2Limits new.
	seen := OrderedCollection new
]

{ #category : 'helpers' }
H1ServerConnectionTest >> status: aString [

	^ { (HPACKHeader name: ':status' value: aString) }
]

{ #category : 'running' }
H1ServerConnectionTest >> tearDown [

	transport ifNotNil: [ transport close ].
	connection ifNotNil: [ connection stop ].
	super tearDown
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testAbandonedWhenTheClientLeaves [
	"My reader hears it while the handler works."

	| reason |
	self serve: [ :stream |
			| gate |
			gate := Semaphore new.
			stream whenAbandoned: [ :failure |
					reason := failure.
					gate signal ].
			seen add: 1.
			gate wait ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self waitUntil: [ seen isNotEmpty ].
	transport close.
	self waitUntil: [ reason isNotNil ].
	self waitUntil: [ server ended includes: server successor ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswer [

	self serveHello.
	self send: 'GET / HTTP/1.1|Host: localhost||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assert: transport isOpen.
	self assertEmpty: server successor streams
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswerBeforeTheBodyHasCome [

	self serveHello.
	self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 2000||abc'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5|connection: close||Hello'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testAnswerForLargeHeaders [

	limits maximumHeaderListSize: 1000.
	self serveEcho.
	server largeHeadersAnswer: (self status: '400') , { (HPACKHeader name: 'why' value: 'large') }.
	self send: 'GET / HTTP/1.1|Host: a|X: ' , (String new: 1000 withAll: $a) , '||'.
	self assertLastAnswer: 'HTTP/1.1 400 Bad Request|why: large|content-length: 0|connection: close||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswerInsteadOfContinue [
	"The body does not come then, or comes for nobody."

	self serveHello.
	self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 2|Expect: 100-continue||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5|connection: close||Hello'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testAnswerOfAnotherLength [

	#( '4' '6' ) with: #( '' 'Hello' ) do: [ :length :body |
			self serve: [ :stream |
					stream sendTogether: [
							stream sendHeaders: (self status: '200') , { (HPACKHeader name: 'content-length' value: length) } endStream: false.
							stream write: 'Hello' asByteArray.
							stream finishSending ] ].
			self send: 'GET / HTTP/1.1|Host: a||GET / HTTP/1.1|Host: a||'.
			self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: ' , length , '||' , body ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswerWhileTheBodyComes [
	"The headers cannot know yet whether the rest comes in time, and it does."

	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			stream write: (self bodyOf: stream) asByteArray.
			stream finishSending ].
	2 timesRepeat: [
			self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 5||'.
			self assertAnswer: 'HTTP/1.1 200 OK|transfer-encoding: chunked||'.
			self send: 'Hello'.
			self assertAnswer: '5|Hello|0||' ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswerWithoutBody [

	self serve: [ :stream | stream sendHeaders: (self status: stream request path allButFirst) endStream: true ].
	self send: 'GET /200 HTTP/1.1|Host: a||GET /204 HTTP/1.1|Host: a||GET /304 HTTP/1.1|Host: a||GET /799 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 0||'.
	self assertAnswer: 'HTTP/1.1 204 No Content||'.
	self assertAnswer: 'HTTP/1.1 304 Not Modified||'.
	self assertAnswer: 'HTTP/1.1 799 |content-length: 0||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testAnswerWithoutLength [

	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			stream write: 'Hello' asByteArray.
			(Delay forMilliseconds: 30) wait.
			stream write: (ByteArray new: 17 withAll: 65).
			stream finishSending ].
	2 timesRepeat: [
			self send: 'GET / HTTP/1.1|Host: a||'.
			self assertAnswer: 'HTTP/1.1 200 OK|transfer-encoding: chunked||5|Hello|11|AAAAAAAAAAAAAAAAA|0||' ]
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testAnswerWithoutTheBodyOfItsLength [
	"Else the client would take the next answer for the body."

	self serve: [ :stream |
			stream
				sendHeaders: (self status: stream request path allButFirst) , { (HPACKHeader name: 'content-length' value: '5') }
				endStream: true ].
	self send: 'HEAD /200 HTTP/1.1|Host: a||GET /304 HTTP/1.1|Host: a||GET /200 HTTP/1.1|Host: a||GET /304 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||'.
	self assertAnswer: 'HTTP/1.1 304 Not Modified|content-length: 5||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5||'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testBodyThatDoesNotCome [

	| failure |
	limits stallSeconds: 0.1.
	self serve: [ :stream |
			[ self bodyOf: stream ]
				on: H2StreamEnded
				do: [ :error | failure := error ] ].
	self send: 'POST / HTTP/1.1|Host: a|Content-Length: 5||abc'.
	self assertLastAnswer: ''.
	self assert: failure class equals: H2Timeout
]

{ #category : 'tests' }
H1ServerConnectionTest >> testChunkedRequest [

	self serveEcho.
	self send: 'POST /1 HTTP/1.1|Host: a|Transfer-Encoding: Chunked||3|abc|0000A;note="x"|0123456789|0||GET /2 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 21||POST /1 abc0123456789'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 7||GET /2 '
]

{ #category : 'tests' }
H1ServerConnectionTest >> testClientWantsToClose [

	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a|Connection: foo, Close||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5|connection: close||Hello'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testDrainLetsTheAnswerLeave [

	| gate |
	gate := Semaphore new.
	self serve: [ :stream |
			seen add: 1.
			gate wait.
			self answer: 'Hello' on: stream ].
	self send: 'GET / HTTP/1.1|Host: a||GET / HTTP/1.1|Host: a||'.
	self waitUntil: [ seen isNotEmpty ].
	connection drain.
	gate signal.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5|connection: close||Hello'.
	self assert: seen size equals: 1
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testDrainWithoutARequest [

	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	connection drain.
	self assertLastAnswer: ''.
	self assert: (connection waitUntilOver: 3000)
]

{ #category : 'tests' }
H1ServerConnectionTest >> testEmptyLinesBeforeARequest [
	"RFC 9112, 2.2"

	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a||||GET / HTTP/1.1|Host: a||'.
	2 timesRepeat: [ self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello' ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testHTTP10 [
	"It knows no chunks, no interim answer and no Host."

	self serve: [ :stream |
			seen add: stream request authority.
			self bodyOf: stream.
			stream sendHeaders: (self status: '200') endStream: false.
			stream write: 'Hello' asByteArray.
			stream finishSending ].
	self send: 'POST / HTTP/1.0|Content-Length: 2|Expect: 100-continue||ab'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|connection: close||Hello'.
	self assert: seen asArray equals: #( 'localhost' )
]

{ #category : 'tests' }
H1ServerConnectionTest >> testHandlerThatWorksAfterItsAnswer [
	"It counts for the limit of streams. A client of HTTP/1.1 cannot know that, so its next request waits."

	| running most |
	limits maximumStreams: 1.
	running := most := 0.
	self serve: [ :stream |
			running := running + 1.
			most := most max: running.
			self answer: 'Hello' on: stream.
			(Delay forMilliseconds: 50) wait.
			running := running - 1 ].
	self send: 'GET / HTTP/1.1|Host: a||GET / HTTP/1.1|Host: a||'.
	2 timesRepeat: [ self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello' ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assert: most equals: 1
]

{ #category : 'tests' }
H1ServerConnectionTest >> testHandlerThatWorksOnHoldsNobody [
	"There is room for another one."

	| gate |
	limits maximumStreams: 2.
	gate := Semaphore new.
	self serve: [ :stream |
			self answer: 'Hello' on: stream.
			stream request path = '/1' ifTrue: [ gate wait ] ].
	self send: 'GET /1 HTTP/1.1|Host: a||GET /2 HTTP/1.1|Host: a||'.
	2 timesRepeat: [ self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello' ].
	gate signal
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testHandlerWithHalfAnAnswer [
	"The client must not take it for a whole one."

	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			stream write: 'Hello' asByteArray.
			self waitUntil: [ stream unsentSize = 0 ].
			stream endUnfinished ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|transfer-encoding: chunked||5|Hello|'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testHandlerWithoutAnswer [
	"The one of H2Server ends the stream in this way."

	self serve: [ :stream | stream endUnfinished ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertLastAnswer: 'HTTP/1.1 500 Internal Server Error|content-length: 0|connection: close||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testHead [
	"The length says what GET would give. A handler that sends the body all the same does no harm."

	self serveHello.
	self send: 'HEAD / HTTP/1.1|Host: a||GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testHeaderWithTheEndOfALine [
	"Else a handler that repeats what a client has said would let it write an answer of its own."

	| failures |
	failures := OrderedCollection new.
	self serve: [ :stream |
			[ stream sendHeaders: (self status: '200') , { (HPACKHeader name: 'x' value: 'a' , String crlf , 'y: b') } endStream: true ]
				on: H2MalformedMessage
				do: [ :error | failures add: error ].
			stream sendHeaders: (self status: '200') endStream: false.
			[ stream finishSendingWithTrailers: { (HPACKHeader name: 'x' value: 'a' , String lf , 'y: b') } ]
				on: H2MalformedMessage
				do: [ :error | failures add: error ].
			stream finishSending ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 0||'.
	self assert: failures size equals: 2
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testHeadersCountAsInHTTP2 [
	"The four pseudo-headers of this request count 170 bytes, and its two lines less."

	limits maximumHeaderListSize: 170.
	self serveEcho.
	self send: 'GET /size HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 10||GET /size '.
	self assert: seen first size equals: 170.
	seen removeAll.
	limits maximumHeaderListSize: 169.
	self assertRefused: 431 after: 'GET /size HTTP/1.1|Host: a||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testHeadersThatConnectionNames [
	"RFC 9110, 7.6.1: they concern only this connection, as in H2MessageWriter."

	self serveEcho.
	self send: 'GET / HTTP/1.1|Host: a|Connection: keep-alive, X-Hop|X-Hop: 1|X-End: 2|connection: X-Other|X-Other: 3||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 6||GET / '.
	self assert: (seen first fields collect: [ :each | each asAssociation ] as: Array) equals: { ('x-end' -> '2') }
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testIdleClient [

	limits idleSeconds: 0.1.
	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testInterruptedAnswer [
	"Nothing has left yet, so there is another answer."

	self serve: [ :stream |
			stream interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x' value: '1') }.
			self should: [ stream sendHeaders: (self status: '200') endStream: true ] raise: H2StreamEnded ].
	2 timesRepeat: [
			self send: 'GET / HTTP/1.1|Host: a||'.
			self assertAnswer: 'HTTP/1.1 504 Gateway Timeout|content-length: 0||' ]
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testInterruptedInTheMiddle [

	self serve: [ :stream |
			stream sendHeaders: (self status: '200') endStream: false.
			self waitUntil: [ stream hasAnswerLeft ].
			stream interruptWithHeaders: (self status: '504') trailers: { (HPACKHeader name: 'x' value: '1') } ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|transfer-encoding: chunked||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testLargeAnswer [
	"More than any window of HTTP/2 at the start, and more than the queue."

	| body |
	body := String new: 1000000 withAll: $a.
	self serve: [ :stream | self answer: body on: stream ].
	transport capacity: 50000.
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 1000000||' , body
]

{ #category : 'tests' }
H1ServerConnectionTest >> testLargeRequest [
	"More than the window, which nobody tells the client."

	| body |
	limits streamWindow: 5000.
	body := String new: 200000 withAll: $a.
	self serveEcho.
	self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 200000||' , body.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 200008||POST /1 ' , body
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testPipelinedPieceWaitsForItsTurn [
	"The time for a request does not begin while the client waits for us."

	limits transferSeconds: 0.1.
	self serve: [ :stream |
			(Delay forMilliseconds: 300) wait.
			self answer: 'Hello' on: stream ].
	self send: 'GET / HTTP/1.1|Host: a||GET / HT'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self send: 'TP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testReaderThatDoesNotRead [

	| failure |
	limits stallSeconds: 0.1.
	self serve: [ :stream |
			[ self answer: (String new: 1000000 withAll: $a) on: stream ]
				on: H2StreamEnded
				do: [ :error | failure := error ] ].
	transport capacity: 1000.
	self send: 'GET / HTTP/1.1|Host: a||'.
	self waitUntil: [ failure isNotNil ]
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testRecentFrames [

	self serveHello.
	self send: 'POST / HTTP/1.1|Host: a|Content-Length: 1||a'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5|'.
	self assert: (server successor recentFrames first: 1) first typeName equals: 'HEADERS'.
	self assert: server successor recentFrames last isSent
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesDoubtfulLengths [
	"Request smuggling (RFC 9112, 11.2)"

	#( 'Content-Length: 1|Content-Length: 2' 'Content-Length: 1, 1' 'Content-Length: +1' 'Content-Length: -1' 'Content-Length: 0x1'
	   'Content-Length: ' 'Content-Length: 1 1' 'Content-Length: 9999999999999999999' 'Content-Length: 5|Transfer-Encoding: chunked' )
		do: [ :each | self assertRefused: 400 after: 'POST / HTTP/1.1|Host: a|' , each , '||' ].
	#( 'Transfer-Encoding: gzip, chunked' 'Transfer-Encoding: identity' 'Transfer-Encoding: xchunked' 'Transfer-Encoding: chunked|Transfer-Encoding: chunked'
	   'Transfer-Encoding: ' ) do: [ :each | self assertRefused: 501 after: 'POST / HTTP/1.1|Host: a|' , each , '||' ].
	self assertRefused: 400 after: 'POST / HTTP/1.0|Host: a|Transfer-Encoding: chunked||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesEveryRequest [
	"No handler ends, so there is nothing to wait for."

	limits maximumStreams: 0.
	self assertRefused: 503 after: 'GET / HTTP/1.1|Host: a||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesHalfThePrefaceOfHTTP2 [

	self serveEcho.
	self send: 'PRI * HTTP/2.0||XX||||'.
	self assertLastAnswer: 'HTTP/1.1 505 HTTP Version Not Supported|content-length: 0|connection: close||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesHeadersThatAreTooLarge [

	limits maximumHeaderListSize: 1000.
	self assertRefused: 431 after: 'GET /' , (String new: 1000 withAll: $a) , ' HTTP/1.1|Host: a||'.
	self assertRefused: 431 after: 'GET / HTTP/1.1|Host: a|X: ' , (String new: 1000 withAll: $a) , '||'.
	self assertRefused: 431 after: 'GET / HTTP/1.1|Host: a|' , ('|' join: ((1 to: 40) collect: [ :each | 'a: b' ])) , '||'.
	self assertRefused: 431 after: (String new: 5000 withAll: $a)
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesLinesWithAnotherEnd [
	"Programs that do not agree where a line ends do not agree where a request ends."

	| lf cr |
	lf := String lf.
	cr := String cr.
	{
		('GET / HTTP/1.1' , lf , 'Host: a' , lf , lf).
		('GET / HTTP/1.1|Host: a|X: 1' , lf , 'Y: 1||').
		('GET / HTTP/1.1|Host: a|X: 1' , cr , 'Y: 1||').
		('GET / HTTP/1.1|Host: a|X: 1' , (String with: Character null) , '||') } do: [ :each | self assertRefused: 400 after: each ]
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesTrailersThatDoNotEnd [

	limits maximumHeaderListSize: 1000.
	self serveEcho.
	self send: 'POST / HTTP/1.1|Host: a|Transfer-Encoding: chunked||0|' , (String new: 2000 withAll: $a).
	self assertLastAnswer: 'HTTP/1.1 431 Request Header Fields Too Large|content-length: 0|connection: close||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesWhatIsNotHTTP [
	"Such as a client that speaks TLS."

	self serveEcho.
	transport send: #[ 22 3 1 2 0 1 0 1 252 3 3 10 ] count: 12 within: 5.
	self assertLastAnswer: 'HTTP/1.1 400 Bad Request|content-length: 0|connection: close||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesWrongChunks [
	"The handler runs already, and has sent nothing."

	{
		'x|abc|'.
		'|'.
		'-1|'.
		'0x1|'.
		'1 1|'.
		'1234567890123456|'.
		'3|abcd|'.
		('1;' , (String new: 300 withAll: $a) , '|').
		'0|a b: 1||'.
		'0|transfer-encoding: 1||' } do: [ :each |
			self serveEcho.
			self send: 'POST / HTTP/1.1|Host: a|Transfer-Encoding: chunked||' , each , 'GET / HTTP/1.1|Host: a||'.
			self assertLastAnswer: 'HTTP/1.1 400 Bad Request|content-length: 0|connection: close||' ]
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesWrongFirstLines [

	#( 'GET  / HTTP/1.1' ' GET / HTTP/1.1' 'GET / HTTP/1.1 ' 'GET / HTTP/1.1.1' 'GET /a b HTTP/1.1' 'GET / XHTTP/1.1'
	   'GET a HTTP/1.1' 'GET ftp://a/ HTTP/1.1' 'GET * HTTP/1.1' ) do: [ :each | self assertRefused: 400 after: each , '|Host: a||' ].
	self assertRefused: 505 after: 'GET / HTTP/2.0|Host: a||'.
	self assertRefused: 501 after: 'CONNECT a:80 HTTP/1.1|Host: a:80||'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testRefusesWrongHeaders [

	#( 'Host: a|Two words: 1' 'Host: a|Name : 1' 'Host: a|: 1' 'Host: a|:path: /b' 'Host: a|name' 'Host: a| folded: 1'
	   'Host: a|X: 1|	2' 'X: 1' 'Host: a|Host: a' 'Host: a|Host: b' 'Host:' 'Host: b@a' ) do: [ :each |
		self assertRefused: 400 after: 'GET / HTTP/1.1|' , each , '||' ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testRequestByteAfterByte [

	self serveEcho.
	'POST /1 HTTP/1.1|Host: a|Transfer-Encoding: chunked||3|abc|0||' do: [ :each |
			self send: each asString.
			Processor yield ].
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 11||POST /1 abc'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testRequestLooksLikeHTTP2 [
	"A handler sees no difference. What only concerns the connection is left out."

	self serveEcho.
	self send:
		'POST /a?b=1 HTTP/1.1|HOST: example.com:80|X-One:  1 |x-one:2|Content-Length: 2|Connection: keep-alive|Keep-Alive: 5|TE: gzip||hi'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 14||POST /a?b=1 hi'.
	self assert: (seen first headers collect: [ :each | each asAssociation ]) equals: {
			(':method' -> 'POST').
			(':scheme' -> 'http').
			(':authority' -> 'example.com:80').
			(':path' -> '/a?b=1').
			('x-one' -> '1').
			('x-one' -> '2').
			('content-length' -> '2') }
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testRequestThatWaitsIsNotIdle [
	"It is here, and waits for the handler of the one before, longer than it takes until the times are looked at. The time without a request begins after that handler."

	limits
		maximumStreams: 1;
		idleSeconds: 0.1.
	self serve: [ :stream |
			self answer: 'Hello' on: stream.
			stream request path = '/1' ifTrue: [ (Delay forMilliseconds: 700) wait ] ].
	self send: 'GET /1 HTTP/1.1|Host: a||GET /2 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assertLastAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'
]

{ #category : 'tests - refused' }
H1ServerConnectionTest >> testSaysNothingToWhatIsNotHTTP [
	"h2spec begins with such a line, and wants an end that is not HTTP/1.1."

	#( 'INVALID CONNECTION PREFACE' 'GET /' 'GET / http/1.1' 'EHLO a' ) do: [ :each |
			self serveEcho.
			self send: each , '||'.
			self assertLastAnswer: '' ].
	self assertEmpty: seen
]

{ #category : 'tests' }
H1ServerConnectionTest >> testSeveralRequests [
	"Also when they come together: the answers keep their order."

	self serveEcho.
	self send: 'GET /1 HTTP/1.1|Host: a||POST /2 HTTP/1.1|Host: a|Content-Length: 3||abc|GET /3 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 7||GET /1 '.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 11||POST /2 abc'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 7||GET /3 '.
	self send: 'GET /4 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 7||GET /4 '
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testSilentClient [
	"The one that says a little gets no more time than the one that says nothing."

	limits handshakeSeconds: 0.1.
	self serveHello.
	self send: '|'.
	self assertLastAnswer: ''
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testSlowHead [

	limits transferSeconds: 0.05.
	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a|'.
	self assertLastAnswer: ''
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testSlowReaderGetsTheLastAnswer [
	"It takes longer than the frames of the end of HTTP/2 would get."

	| body received |
	body := String new: 60000 withAll: $a.
	self serve: [ :stream | self answer: body on: stream ].
	transport capacity: 500.
	self send: 'GET / HTTP/1.1|Host: a|Connection: close||'.
	received := WriteStream on: String new.
	[ transport isOpen ] whileTrue: [
			received nextPutAll: (self receive: 500).
			(Delay forMilliseconds: 20) wait ].
	self assert: received contents equals: (self text: 'HTTP/1.1 200 OK|content-length: 60000|connection: close||' , body) asString
]

{ #category : 'tests - ending' }
H1ServerConnectionTest >> testStop [

	| failure |
	self serve: [ :stream |
			seen add: 1.
			[ self bodyOf: stream ]
				on: H2StreamEnded
				do: [ :error | failure := error ] ].
	self send: 'POST / HTTP/1.1|Host: a|Content-Length: 5||'.
	self waitUntil: [ seen isNotEmpty ].
	connection stop.
	self assertLastAnswer: ''.
	self waitUntil: [ failure isNotNil ]
]

{ #category : 'tests' }
H1ServerConnectionTest >> testTrailersOfARequestOfAnOlderVersion [
	"The version that read the headers of this request did not keep what Connection says, and has nil for it."

	| reader |
	self serveEcho.
	self send: 'POST /1 HTTP/1.1|Host: a|Transfer-Encoding: chunked||1|a|'.
	self waitUntil: [ seen isNotEmpty ].
	reader := (connection instVarNamed: #successor) instVarNamed: #reader.
	reader instVarNamed: #connectionOptions put: nil.
	self send: '1|b|0|X-End: 1||GET /2 HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 10||POST /1 ab'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 7||GET /2 '
]

{ #category : 'tests' }
H1ServerConnectionTest >> testTrailersOfTheAnswer [
	"They need chunks, so the length does not count any more."

	self serve: [ :stream |
			stream trailersToSend: [ { ('Sum' -> 97) } ].
			stream
				sendHeaders: (self status: '200') , { (HPACKHeader name: 'content-length' value: '1') } endStream: false;
				write: 'a' asByteArray;
				finishBody ].
	self send: 'GET / HTTP/1.1|Host: a||'.
	self assertAnswer: 'HTTP/1.1 200 OK|transfer-encoding: chunked||1|a|0|sum: 97||'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testTrailersOfTheRequest [

	| trailers |
	self serve: [ :stream |
			self bodyOf: stream.
			trailers := stream trailers fields.
			self answer: 'Hello' on: stream ].
	self send: 'POST /1 HTTP/1.1|Host: a|Transfer-Encoding: chunked||1|a|0|Sum: 97||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assert: (trailers collect: [ :each | each asAssociation ] as: Array) equals: { ('sum' -> '97') }
]

{ #category : 'tests' }
H1ServerConnectionTest >> testTrailersThatConnectionNames [
	"They are left out as the headers are."

	| trailers |
	self serve: [ :stream |
			self bodyOf: stream.
			trailers := stream trailers
				            ifNil: [ #(  ) ]
				            ifNotNil: [ :list | list fields collect: [ :each | each asAssociation ] as: Array ].
			self answer: 'Hello' on: stream ].
	self send: 'POST / HTTP/1.1|Host: a|Connection: X-Hop|X-Hop: 1|Transfer-Encoding: chunked||1|a|0|x-hop: 2|X-End: 3||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assert: trailers equals: { ('x-end' -> '3') }.
	self send: 'POST / HTTP/1.1|Host: a|Connection: X-Hop|Transfer-Encoding: chunked||1|a|0|X-Hop: 2||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assertEmpty: trailers.
	self send: 'POST / HTTP/1.1|Host: a|Transfer-Encoding: chunked||1|a|0|X-Hop: 2||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'.
	self assert: trailers equals: { ('x-hop' -> '2') }
]

{ #category : 'tests' }
H1ServerConnectionTest >> testUpgradeIsIgnored [
	"RFC 9113, 3.1"

	self serveHello.
	self send: 'GET / HTTP/1.1|Host: a|Connection: Upgrade, HTTP2-Settings|Upgrade: h2c|HTTP2-Settings: AAMAAABkAAQAAP__||'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 5||Hello'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testWaitsForContinue [
	"RFC 9110, 10.1.1: the client sends the body when it hears that somebody wants it."

	self serveEcho.
	self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 2|Expect: 100-continue||'.
	self assertAnswer: 'HTTP/1.1 100 Continue||'.
	self send: 'ab'.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 10||POST /1 ab'
]

{ #category : 'tests' }
H1ServerConnectionTest >> testWholeAddressAsTarget [
	"RFC 9112, 3.2.2: its host counts."

	self serveEcho.
	#( 'GET http://b:8/x?y' 'GET http://b:8' 'GET HTTPS://b:8?y' 'OPTIONS http://b:8' 'OPTIONS *' ) do: [ :each |
		self send: each , ' HTTP/1.1|Host: a||' ].
	#( 'GET /x?y ' 'GET / ' 'GET /?y ' 'OPTIONS * ' 'OPTIONS * ' ) do: [ :each |
		self assertAnswer: 'HTTP/1.1 200 OK|content-length: ' , each size asString , '||' , each ].
	self assert: (seen collect: [ :each | each authority ] as: Array) equals: #( 'b:8' 'b:8' 'b:8' 'b:8' 'a' )
]

{ #category : 'tests' }
H1ServerConnectionTest >> testWindowHoldsTheClient [
	"What nobody reads stays in the network."

	| gate |
	limits streamWindow: 5000.
	gate := Semaphore new.
	self serve: [ :stream |
			gate wait.
			self answer: (self bodyOf: stream) size asString on: stream ].
	self send: 'POST /1 HTTP/1.1|Host: a|Content-Length: 200000||' , (String new: 200000 withAll: $a).
	self waitUntil: [
		server successor isNotNil and: [ server successor streams isNotEmpty and: [ server successor streams first unreadSize = 5000 ] ] ].
	(Delay forMilliseconds: 100) wait.
	self assert: server successor streams first unreadSize equals: 5000.
	gate signal.
	self assertAnswer: 'HTTP/1.1 200 OK|content-length: 6||200000'
]

{ #category : 'helpers' }
H1ServerConnectionTest >> text: aString [
	"A bar is the end of a line."

	^ (aString copyReplaceAll: '|' with: String crlf) asByteArray
]

{ #category : 'helpers' }
H1ServerConnectionTest >> waitUntil: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 3000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	self assert: aBlock value
]
