"
I test H2Client and H2Exchange in memory. The other side is an H2ServerConnection with a handler of the test, or an H2RawPeer whose frames the test writes.
"
Class {
	#name : 'H2ClientTest',
	#superclass : 'TestCase',
	#instVars : [
		'client',
		'server',
		'connections',
		'peers'
	],
	#category : 'HTTP2-Tests-Client',
	#package : 'HTTP2-Tests',
	#tag : 'Client'
}

{ #category : 'helpers' }
H2ClientTest >> answer: aString on: streamId of: aPeer [

	aPeer sendHeaders: { (':status' -> '200') } on: streamId endStream: false.
	aPeer sendData: aString asByteArray on: streamId endStream: true
]

{ #category : 'helpers' }
H2ClientTest >> serve: aBlock [
	"The block gets the whole ZnRequest and answers the ZnResponse."

	self serveStreams: [ :stream |
			| request |
			request := stream request asZnRequest.
			(H2EntityReader on: stream) readInto: request.
			(H2MessageWriter response: (aBlock value: request)) writeOn: stream ]
]

{ #category : 'helpers' }
H2ClientTest >> serveStreams: aBlock [

	server := H2ScriptedServer handler: aBlock.
	client connector: [ :transport |
			| connection |
			connection := H2ServerConnection on: transport limits: H2Limits new.
			connection server: server.
			connections add: connection.
			connection startAt: Processor lowIOPriority ]
]

{ #category : 'running' }
H2ClientTest >> setUp [

	super setUp.
	connections := OrderedCollection new.
	peers := OrderedCollection new.
	client := H2MemoryClient to: 'http://localhost'.
	self serve: [ :request | ZnResponse ok: (ZnEntity text: request uri pathPrintString) ]
]

{ #category : 'running' }
H2ClientTest >> tearDown [

	client closeNow.
	connections do: [ :each | each stop ].
	peers do: [ :each | each close ].
	super tearDown
]

{ #category : 'tests' }
H2ClientTest >> testBodyThatFails [
	"The error of the block reaches the one who asks for the answer."

	| request |
	request := client request: #POST path: '/'.
	request entity: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out | self error: 'no more bytes' ]).
	self
		should: [ client execute: request ]
		raise: H2Error
		whoseDescriptionIncludes: 'no more bytes'
		description: 'says why'.
	self assert: connections size equals: 1
]

{ #category : 'tests' }
H2ClientTest >> testCancel [

	| exchange |
	self usePeers: [ :peer :index | peer next: H2HeadersFrame ].
	exchange := client getAsync: '/'.
	[
		(Delay forMilliseconds: 50) wait.
		exchange cancel ] fork.
	self should: [ exchange value ] raise: H2StreamEnded.
	self assert: exchange isCancelled.
	self assert: peers size equals: 1
]

{ #category : 'tests' }
H2ClientTest >> testCancelBeforeItIsSent [

	| exchange |
	exchange := client exchangeFor: (client request: #GET path: '/').
	exchange
		cancel;
		start.
	self should: [ exchange value ] raise: H2StreamEnded
]

{ #category : 'tests - new connections' }
H2ClientTest >> testClose [
	"The request on its way still gets its answer."

	| go exchange |
	go := Semaphore new.
	self serve: [ :request |
			request uri lastPathSegment = 'slow' ifTrue: [ go wait ].
			ZnResponse ok: (ZnEntity text: request uri pathPrintString) ].
	exchange := client getAsync: '/slow'.
	client close.
	self deny: client isConnected.
	self assert: (client get: '/new') contents equals: '/new'.
	go signal.
	self assert: exchange value contents equals: '/slow'.
	self assert: connections size equals: 2
]

{ #category : 'tests - new connections' }
H2ClientTest >> testConnectErrorReachesAll [
	"Those that waited while another process connected share its error."

	| tries errors done |
	tries := 0.
	errors := OrderedCollection new.
	done := Semaphore new.
	client connector: [ :transport |
			tries := tries + 1.
			(Delay forMilliseconds: 100) wait.
			H2TransportError signal: 'nobody there' ].
	5 timesRepeat: [
			[
				[ client get: '/' ]
					on: H2TransportError
					do: [ :error | errors add: error ].
				done signal ] fork ].
	5 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: errors asSet size equals: 5.
	self assert: tries equals: 1
]

{ #category : 'tests' }
H2ClientTest >> testDefaultHeaders [

	| request |
	self serve: [ :request1 | ZnResponse ok: (ZnEntity text: (request1 headers at: 'X-Token')) ].
	client headerAt: 'X-Token' put: 'one'.
	self assert: (client get: '/') contents equals: 'one'.
	request := client request: #GET path: '/'.
	request headers at: 'X-Token' put: 'two'.
	self assert: (client execute: request) contents equals: 'two'
]

{ #category : 'tests' }
H2ClientTest >> testGet [

	| response |
	response := client get: '/items/1'.
	self assert: response isSuccess.
	self assert: response contents equals: '/items/1'
]

{ #category : 'tests - new connections' }
H2ClientTest >> testGetIsSentAgain [

	self usePeers: [ :peer :index |
			peer next: H2HeadersFrame.
			index = 1
				ifTrue: [ peer close ]
				ifFalse: [ self answer: 'again' on: 1 of: peer ] ].
	self assert: (client get: '/') contents asString equals: 'again'
]

{ #category : 'tests' }
H2ClientTest >> testGzip [
	"Zinc compresses what the headers call gzip, in both directions."

	self serve: [ :request |
			| response |
			response := ZnResponse ok: (ZnEntity text: (String new: 5000 withAll: $a)).
			response headers at: 'Content-Encoding' put: 'gzip'.
			response ].
	self assert: (client get: '/') contents equals: (String new: 5000 withAll: $a).
	self assert: client connection isEstablished
]

{ #category : 'tests' }
H2ClientTest >> testGzipWithLength [
	"The length counts the compressed bytes."

	self serveStreams: [ :stream |
			| bytes |
			bytes := ByteArray streamContents: [ :out |
					         (GZipWriteStream on: out)
						         nextPutAll: (ByteArray new: 5000 withAll: 97);
						         finish ].
			stream
				sendHeaders: {
						(HPACKHeader name: ':status' value: '200').
						(HPACKHeader name: 'content-type' value: 'text/plain').
						(HPACKHeader name: 'content-encoding' value: 'gzip').
						(HPACKHeader name: 'content-length' value: bytes size asString) }
				endStream: false;
				write: bytes;
				finishSending ].
	self assert: (client get: '/') contents equals: (String new: 5000 withAll: $a)
]

{ #category : 'tests' }
H2ClientTest >> testHead [

	| response |
	self serveStreams: [ :stream |
			stream
				sendHeaders: {
						(HPACKHeader name: ':status' value: '200').
						(HPACKHeader name: 'content-length' value: '1000') }
				endStream: true ].
	response := client head: '/'.
	self assert: response isSuccess.
	self assert: response contentLength equals: 1000
]

{ #category : 'tests' }
H2ClientTest >> testLargeBodies [

	| bytes |
	bytes := ByteArray new: 3000000 withAll: 7.
	self serve: [ :request | ZnResponse ok: (ZnEntity bytes: request contents) ].
	self assert: (client post: '/' contents: bytes) contents equals: bytes
]

{ #category : 'tests' }
H2ClientTest >> testMalformedRequest [
	"The one who made the request learns it at once, and nothing is sent."

	| request |
	request := client request: #GET path: '/'.
	request headers at: 'X-Two' put: ('a{1}b' format: { String lf }).
	self should: [ client executeAsync: request ] raise: H2MalformedMessage.
	self assertEmpty: connections
]

{ #category : 'tests' }
H2ClientTest >> testManyProcessesShareOneConnection [

	| results done |
	results := Array new: 30.
	done := Semaphore new.
	1 to: 30 do: [ :index |
			[
				results at: index put: (client get: '/' , index asString) contents.
				done signal ] fork ].
	30 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: results equals: ((1 to: 30) collect: [ :each | '/' , each asString ]).
	self assert: connections size equals: 1
]

{ #category : 'tests' }
H2ClientTest >> testManyRequestsShareOneConnection [

	| exchanges |
	exchanges := (1 to: 50) collect: [ :each | client getAsync: '/' , each asString ].
	self assert: (exchanges collect: [ :each | each value contents ]) equals: ((1 to: 50) collect: [ :each | '/' , each asString ]).
	self assert: connections size equals: 1
]

{ #category : 'tests - new connections' }
H2ClientTest >> testNewConnectionAfterTheEnd [

	self assert: (client get: '/1') contents equals: '/1'.
	connections first stop.
	self assert: (client connection waitUntilOver: 3000).
	self assert: (client get: '/2') contents equals: '/2'.
	self assert: connections size equals: 2
]

{ #category : 'tests' }
H2ClientTest >> testNoTrailers [

	| exchange |
	exchange := client getAsync: '/'.
	exchange value.
	self assertEmpty: exchange trailers
]

{ #category : 'tests' }
H2ClientTest >> testOtherOrigin [

	self
		should: [ client get: 'http://example.com/' ]
		raise: Error
		whoseDescriptionIncludes: 'localhost'
		description: 'names the server'.
	self assertEmpty: connections
]

{ #category : 'tests' }
H2ClientTest >> testPost [

	self serve: [ :request | ZnResponse ok: (ZnEntity text: request method , ' ' , request contents reversed) ].
	self assert: (client post: '/' contents: 'abc') contents equals: 'POST cba'.
	self assert: (client put: '/' contents: 'abc') contents equals: 'PUT cba'
]

{ #category : 'tests' }
H2ClientTest >> testPostBytes [

	self serve: [ :request | ZnResponse ok: (ZnEntity bytes: request contents reversed) ].
	self assert: (client post: '/' contents: #[ 1 2 3 ]) contents equals: #[ 3 2 1 ]
]

{ #category : 'tests - new connections' }
H2ClientTest >> testPostIsNotSentTwice [
	"The server got it, and nobody knows what it did with it."

	self usePeers: [ :peer :index |
			peer next: H2HeadersFrame.
			peer close ].
	self should: [ client post: '/' contents: 'x' ] raise: H2StreamEnded.
	self assert: peers size equals: 1
]

{ #category : 'tests - new connections' }
H2ClientTest >> testRefusedRequestIsSentAgain [
	"Also a POST, for the server says that it did nothing."

	self usePeers: [ :peer :index |
			peer next: H2HeadersFrame.
			peer send: (H2ResetFrame streamId: 1 code: H2ErrorCode refusedStream).
			peer next: H2HeadersFrame.
			self answer: 'again' on: 3 of: peer ].
	self assert: (client post: '/' contents: 'x') contents asString equals: 'again'.
	self assert: peers size equals: 1
]

{ #category : 'tests - new connections' }
H2ClientTest >> testRequestsThatWaitGoToTheNewConnection [
	"The server answers the first one of four and ends the connection. Nobody has asked for the answers yet."

	| exchanges |
	self usePeers: [ :peer :index |
			index = 1
				ifTrue: [
						4 timesRepeat: [ peer next: H2HeadersFrame ].
						peer send: (H2GoAwayFrame lastStreamId: 1 code: H2ErrorCode noError text: '').
						self answer: 'old' on: 1 of: peer ]
				ifFalse: [
						3 timesRepeat: [
								| id |
								id := (peer next: H2HeadersFrame) streamId.
								self answer: 'new' on: id of: peer ] ] ].
	exchanges := (1 to: 4) collect: [ :each | client getAsync: '/' , each asString ].
	self assert: (exchanges collect: [ :each | each value contents asString ] as: Array) equals: #( 'old' 'new' 'new' 'new' ).
	self assert: peers size equals: 2
]

{ #category : 'tests - new connections' }
H2ClientTest >> testServerSpeaksHTTP11 [

	client connector: [ :transport |
			| peer |
			peer := peers add: (H2RawPeer on: transport).
			peer sendBytes: 'HTTP/1.1 400 Bad Request' asByteArray ].
	self
		should: [ client get: '/' ]
		raise: H2NotSupported
		whoseDescriptionIncludes: 'HTTP/1.1'
		description: 'says why'.
	self assert: peers size equals: 1
]

{ #category : 'tests - new connections' }
H2ClientTest >> testServerThatAlwaysRefuses [

	| count |
	count := 0.
	self usePeers: [ :peer :index |
			[
				| id |
				id := (peer next: H2HeadersFrame) streamId.
				count := count + 1.
				peer send: (H2ResetFrame streamId: id code: H2ErrorCode refusedStream) ] repeat ].
	self should: [ client get: '/' ] raise: H2StreamEnded.
	self assert: count equals: H2Exchange maximumAttempts + 1
]

{ #category : 'tests' }
H2ClientTest >> testStreamedAnswer [
	"The headers and the first bytes are there while the server still writes."

	| more exchange in |
	more := Semaphore new.
	self serveStreams: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			stream write: 'one' asByteArray.
			more wait.
			stream write: 'two' asByteArray.
			stream finishSending ].
	exchange := client getAsync: '/'.
	in := exchange response entity stream.
	self assert: (in next: 3) equals: 'one' asByteArray.
	more signal.
	self assert: in upToEnd equals: 'two' asByteArray
]

{ #category : 'tests' }
H2ClientTest >> testStreamedRequest [
	"The two bodies go on at the same time."

	| exchange toSend in |
	toSend := AtomicSharedQueue new.
	self serveStreams: [ :stream |
			| bytes count |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			bytes := ByteArray new: 100.
			[ (count := stream readInto: bytes startingAt: 1 count: 100) > 0 ] whileTrue: [ stream write: (bytes first: count) reversed ].
			stream finishSending ].
	exchange := client executeAsync: ((client request: #POST path: '/')
			             entity: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
							              | next |
							              [
								              (next := toSend
									                       waitForNewItems;
									                       next) isEmpty ] whileFalse: [
									              out
										              nextPutAll: next;
										              flush ] ]);
			             yourself).
	in := exchange response entity stream.
	toSend nextPut: #[ 1 2 3 ].
	self assert: (in next: 3) equals: #[ 3 2 1 ].
	toSend nextPut: #[ 4 5 ].
	self assert: (in next: 2) equals: #[ 5 4 ].
	toSend nextPut: #[  ].
	self assert: in atEnd
]

{ #category : 'tests' }
H2ClientTest >> testTerminatedReaderCancels [
	"A process that waits for a whole answer takes its request with it."

	| process code |
	self usePeers: [ :peer :index |
			peer next: H2HeadersFrame.
			peer sendHeaders: { (':status' -> '200') } on: 1 endStream: false.
			code := (peer next: H2ResetFrame) code ].
	process := [ client get: '/' ] fork.
	(Delay forMilliseconds: 100) wait.
	process terminate.
	(Delay forMilliseconds: 100) wait.
	self assert: code equals: H2ErrorCode cancel
]

{ #category : 'tests' }
H2ClientTest >> testTimeLimit [
	"It counts for the whole answer, also while bytes come."

	self serveStreams: [ :stream |
			stream sendHeaders: { (HPACKHeader name: ':status' value: '200') } endStream: false.
			100 timesRepeat: [
					stream write: #[ 1 ].
					(Delay forMilliseconds: 20) wait ].
			stream finishSending ].
	client timeLimit: 0.2.
	self should: [ client get: '/' ] raise: H2Timeout
]

{ #category : 'tests' }
H2ClientTest >> testTimeout [

	self usePeers: [ :peer :index | peer next: H2HeadersFrame ].
	client timeout: 0.1.
	self should: [ client get: '/' ] raise: H2Timeout.
	self assert: peers size equals: 1
]

{ #category : 'tests' }
H2ClientTest >> testTrailers [

	| exchange |
	self serveStreams: [ :stream |
			| request sum |
			request := stream request asZnRequest.
			(H2EntityReader on: stream) readInto: request.
			sum := stream trailers fields first value.
			stream trailersToSend: [ { ('X-Sum' -> sum) } ].
			(H2MessageWriter response: (ZnResponse ok: (ZnEntity text: request contents))) writeOn: stream ].
	exchange := client exchangeFor: (client request: #POST path: '/' contents: 'abc').
	exchange
		trailers: [ { ('X-Sum' -> 6) } ];
		start.
	self assert: exchange value contents equals: 'abc'.
	self assert: (exchange trailers at: 'X-Sum') equals: '6'
]

{ #category : 'tests' }
H2ClientTest >> testURLs [

	#( 'ftp://localhost' 'localhost' ) do: [ :each |
			self
				should: [ H2Client to: each ]
				raise: Error
				whoseDescriptionIncludes: 'starts with https://'
				description: 'says what it takes' ]
]

{ #category : 'helpers' }
H2ClientTest >> usePeers: aBlock [
	"The block gets the H2RawPeer of each new connection, after the settings, and runs in a process of its own."

	client connector: [ :transport |
			| peer |
			peer := H2RawPeer on: transport.
			peers add: peer.
			[
				[
					peer
						skipClientPreface;
						sendSettings: #(  ).
					aBlock value: peer value: peers size ]
					on: H2Error
					do: [ ] ] fork ]
]
