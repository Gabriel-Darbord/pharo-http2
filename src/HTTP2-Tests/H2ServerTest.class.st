"
I test H2Server over sockets of this machine, on a port that the system chooses.
"
Class {
	#name : 'H2ServerTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client',
		'peers'
	],
	#category : 'HTTP2-Tests-Server',
	#package : 'HTTP2-Tests',
	#tag : 'Server'
}

{ #category : 'helpers' }
H2ServerTest >> headersFor: aPath [

	^ {
		  (':method' -> 'GET').
		  (':scheme' -> 'http').
		  (':authority' -> 'localhost').
		  (':path' -> aPath) }
]

{ #category : 'helpers' }
H2ServerTest >> newPeer [
	"A client whose frames the test writes. Its handshake is over."

	| peer |
	peer := H2RawPeer on: (H2SocketTransport connectTo: 'localhost' port: server port within: 5).
	peers add: peer.
	peer
		sendClientPreface;
		sendSettings: #(  ).
	[ (peer next: H2SettingsFrame) isAcknowledgment ] whileFalse.
	^ peer
]

{ #category : 'running' }
H2ServerTest >> setUp [

	super setUp.
	peers := OrderedCollection new.
	server := H2Server on: 0.
	server
		bindingAddress: NetNameResolver loopBackAddress;
		onRequest: [ :request | ZnResponse ok: (ZnEntity text: request uri pathPrintString) ].
	self startServer
]

{ #category : 'running' }
H2ServerTest >> startServer [

	server start.
	self waitUntil: [ server isRunning ].
	client := H2Client to: server localUrl
]

{ #category : 'running' }
H2ServerTest >> tearDown [
	"The client ends first: two sides that end at the same moment wait for each other for a second."

	client closeNow.
	client connection ifNotNil: [ :connection | connection waitUntilOver: 3000 ].
	peers do: [ :each | each close ].
	server stopNow.
	super tearDown
]

{ #category : 'tests' }
H2ServerTest >> testAnswerClosesItsFile [
	"Also when the answer has no body."

	| streams |
	streams := OrderedCollection new.
	server onRequest: [ :request |
			streams add: 'Hello' asByteArray readStream.
			(ZnResponse ok: (ZnStreamingEntity type: ZnMimeType textPlain length: 5))
				in: [ :response | response entity stream: streams last ];
				statusLine: (ZnStatusLine code: request uri lastPathSegment asInteger);
				yourself ].
	self assert: (client get: '/200') contents equals: 'Hello'.
	self assert: (client get: '/304') code equals: 304
]

{ #category : 'tests - errors' }
H2ServerTest >> testAnswerThatBreaksARule [

	server onRequest: [ :request |
			ZnResponse new
				statusLine: (ZnStatusLine code: request uri lastPathSegment asInteger);
				headers: (ZnHeaders new
						 at: 'X-One' put: ('a{1}b' format: { String cr });
						 yourself);
				yourself ].
	self assert: (client get: '/200') code equals: 500.
	self assert: (client get: '/101') code equals: 500
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testAuthenticator [

	| request |
	server authenticator: (ZnBasicAuthenticator username: 'foo' password: 'secret').
	self assert: (client get: '/') code equals: 401.
	request := client request: #GET path: '/'.
	request setBasicAuthenticationUsername: 'foo' password: 'secret'.
	self assert: (client execute: request) isSuccess
]

{ #category : 'tests - limits' }
H2ServerTest >> testBodyThatNeverFits [
	"No later attempt can help."

	server limits maximumBodyBytes: 100000.
	self assert: (client post: '/' contents: (ByteArray new: 90000)) code equals: 413.
	self assert: (client post: '/' contents: (ByteArray new: 20000)) isSuccess
]

{ #category : 'tests - limits' }
H2ServerTest >> testCompressedBodyWaitsPacked [
	"A few bytes that become many must not take the room of the others before the request is complete."

	| peer random packed |
	random := Random seed: 1.
	packed := ByteArray streamContents: [ :out |
			          (GZipWriteStream on: out)
				          nextPutAll: ((1 to: 150000) collect: [ :each | random nextInteger: 255 ] as: ByteArray);
				          nextPutAll: (ByteArray new: 3000000);
				          close ].
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') , { ('content-encoding' -> 'gzip') } on: 1 endStream: false.
	1 to: packed size by: 10000 do: [ :start |
	peer sendData: (packed copyFrom: start to: (start + 9999 min: packed size)) on: 1 endStream: false ].
	self waitUntil: [ server heldBodyBytes >= packed size ].
	(Delay forMilliseconds: 200) wait.
	self assert: server heldBodyBytes equals: packed size.
	peer sendData: #[  ] on: 1 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '200'
]

{ #category : 'tests - errors' }
H2ServerTest >> testConnect [

	| peer |
	peer := self newPeer.
	peer
		sendHeaders: {
				(':method' -> 'CONNECT').
				(':authority' -> 'example.com:443') }
		on: 1
		endStream: false.
	self assert: peer nextHeaders first equals: ':status' -> '501'
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testCurrentServerAndAddress [

	server onRequest: [ :request |
			ZnResponse ok: (ZnEntity text: ('{1} {2}' format: {
							  ZnCurrentServer value port.
							  (request headers at: ZnConstants remoteAddressHeader) })) ].
	self assert: (client get: '/') contents equals: ('{1} 127.0.0.1' format: { server port })
]

{ #category : 'tests - streams' }
H2ServerTest >> testErrorInAbandonedBlock [
	"The error of a user must end nothing but its own block."

	server onStream: [ :stream |
			stream whenAbandoned: [ 1 / 0 ].
			stream cancel ].
	self should: [ client get: '/' ] raise: H2StreamEnded.
	server onStream: nil.
	self assert: (client get: '/b') contents equals: '/b'
]

{ #category : 'tests' }
H2ServerTest >> testGet [

	self assert: (client get: '/one') contents equals: '/one'.
	self assert: server connections size equals: 1
]

{ #category : 'tests - errors' }
H2ServerTest >> testHandlerFails [

	server onRequest: [ :request | 1 / 0 ].
	self assert: (client get: '/') code equals: 500
]

{ #category : 'tests - errors' }
H2ServerTest >> testHandlerFailsWhileItWrites [

	server onRequest: [ :request |
			ZnResponse ok: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
						 out
							 nextPutAll: #[ 1 2 3 ];
							 flush.
						 1 / 0 ]) ].
	self should: [ client post: '/' contents: 'x' ] raise: H2StreamEnded.
	self assert: client isConnected
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testHead [

	| response |
	response := client head: '/one'.
	self assert: response isSuccess.
	self assert: response contentLength equals: 4.
	self assert: (client get: '/two') contents equals: '/two'
]

{ #category : 'tests - errors' }
H2ServerTest >> testLargeEntity [

	server maximumEntitySize: 1000.
	self assert: (client post: '/' contents: (ByteArray new: 1000)) isSuccess.
	self assert: (client post: '/' contents: (ByteArray new: 1001)) code equals: 413
]

{ #category : 'tests' }
H2ServerTest >> testManyClients [

	| results done expected |
	results := Array new: 10.
	done := Semaphore new.
	server onRequest: [ :request | ZnResponse ok: (ZnEntity text: request contents) ].
	1 to: 10 do: [ :index |
			[
				| one |
				one := H2Client to: server localUrl.
				results
					at: index
					put: ((1 to: 20) collect: [ :each | (one post: '/' contents: (index * 100 + each) asString) contents asInteger ]).
				one closeNow.
				done signal ] fork ].
	10 timesRepeat: [ self deny: (done waitTimeoutSeconds: 8) ].
	expected := (1 to: 10) collect: [ :index | (1 to: 20) collect: [ :each | index * 100 + each ] ].
	self assert: results equals: expected
]

{ #category : 'tests' }
H2ServerTest >> testManyHeaders [
	"An option of ZnServer. The answer to HEAD has no body, also when it is an error."

	server maximumNumberOfDictionaryEntries: 20.
	#( #GET #HEAD ) do: [ :method |
			| request |
			request := client request: method path: '/'.
			1 to: 30 do: [ :each | request headers at: 'X-' , each asString put: 'yes' ].
			self assert: (client execute: request) code equals: 400 ].
	self assert: (client get: '/') code equals: 200
]

{ #category : 'tests - limits' }
H2ServerTest >> testMaximumConnections [

	| other |
	server limits maximumConnections: 1.
	client get: '/'.
	other := H2Client to: server localUrl.
	self should: [ other get: '/' ] raise: H2Error.
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests - end' }
H2ServerTest >> testNoProcessIsLeft [

	| count |
	count := [ Process allSubInstances count: [ :each | (each name beginsWith: 'HTTP/2') and: [ each isTerminated not ] ] ].
	client get: '/'.
	self assert: count value >= 4.
	client close.
	server stop.
	self waitUntil: [ count value = 0 ]
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testNotModified [

	server onRequest: [ :request |
			ZnResponse new
				statusLine: ZnStatusLine notModified;
				entity: (ZnEntity text: 'nobody may read this');
				yourself ].
	self assert: (client get: '/') code equals: 304.
	self assert: client isConnected
]

{ #category : 'tests - streams' }
H2ServerTest >> testOnStream [
	"The block gets the stream before the body has come, and no Zinc takes part."

	| response |
	server onStream: [ :stream |
			| size bytes |
			bytes := ByteArray new: 100.
			size := stream readInto: bytes startingAt: 1 count: 100.
			stream sendTogether: [
					stream
						sendHeaders: {
								(HPACKHeader name: ':status' value: '200').
								(HPACKHeader name: 'x-path' value: stream request path) }
						endStream: false;
						write: (bytes first: size) reversed;
						finishSending ] ].
	response := client post: '/a' contents: #[ 1 2 3 ].
	self assert: (response headers at: 'X-Path') equals: '/a'.
	self assert: response contents equals: #[ 3 2 1 ]
]

{ #category : 'tests - streams' }
H2ServerTest >> testOnStreamThatFails [
	"The client hears of it at once, and the next request finds the server at work."

	server onStream: [ :stream | 1 / 0 ].
	self should: [ client get: '/' ] raise: H2StreamEnded.
	server onStream: nil.
	self assert: (client get: '/b') contents equals: '/b'
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testRespond [
	"ZnRespond ends a handler early."

	server onRequest: [ :request | ZnRespond signalWith: (ZnResponse redirect: '/other') ].
	self assert: (client get: '/') code equals: 302
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testResponseThatIsKept [
	"A handler can answer the same object again, as with ZnServer."

	| kept notModified |
	kept := ZnResponse ok: (ZnEntity text: 'kept').
	notModified := (ZnResponse ok: (ZnEntity text: 'same'))
		               statusLine: ZnStatusLine notModified;
		               yourself.
	server onRequest: [ :request |
			request uri lastPathSegment = 'kept'
				ifTrue: [ kept ]
				ifFalse: [ notModified ] ].
	3 timesRepeat: [
			self assert: (client get: '/kept') contents equals: 'kept'.
			self assert: (client get: '/other') code equals: 304 ].
	self assert: kept contents equals: 'kept'.
	self assert: notModified contents equals: 'same'
]

{ #category : 'tests - end' }
H2ServerTest >> testRestart [

	client get: '/one'.
	server stop.
	self deny: server isRunning.
	self assertEmpty: server connections.
	server start.
	self waitUntil: [ server isRunning ].
	self assert: (client get: '/two') contents equals: '/two'
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomForBodies [
	"The second body does not fit beside the first, and its request can be sent again later."

	| peer |
	server limits maximumConnectionBodyBytes: 1000.
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') , { ('content-length' -> '600') } on: 1 endStream: false.
	peer sendHeaders: (self headersFor: '/') , { ('content-length' -> '600') } on: 3 endStream: false.
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode refusedStream.
	peer sendData: (ByteArray new: 600) on: 1 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '200'.
	peer sendHeaders: (self headersFor: '/') , { ('content-length' -> '600') } on: 5 endStream: false.
	peer sendData: (ByteArray new: 600) on: 5 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '200'
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomForBodiesOfUnknownLength [

	| request |
	server limits
		streamWindow: 100000;
		maximumBodyBytes: 250000;
		maximumConnectionBodyBytes: 300000.
	request := client request: #POST path: '/'.
	request entity:
		(H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out | out nextPutAll: (ByteArray new: 190000) ]).
	self assert: (client execute: request) isSuccess.
	request := client request: #POST path: '/'.
	request entity:
		(H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out | out nextPutAll: (ByteArray new: 290000) ]).
	self assert: (client execute: request) code equals: 503.
	self waitUntil: [ server connections first runningCount = 0 ].
	self assert: (client get: '/') isSuccess
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomForCompressedBodies [
	"What counts is what they become in memory."

	| request codes |
	server limits maximumBodyBytes: 100000.
	codes := #( 20000 60000 20000 ) collect: [ :size |
			         request := client request: #POST path: '/' contents: (ZnEntity text: (String new: size withAll: $a)).
			         request headers at: 'Content-Encoding' put: 'gzip'.
			         (client execute: request) code ].
	self assert: codes equals: #( 200 413 200 )
]

{ #category : 'tests' }
H2ServerTest >> testRoomForSockets [
	"The VM signals no more semaphores than this, and each socket has three."

	self assert: Smalltalk vm maxExternalSemaphores >= (server limits maximumConnections * 3)
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomForStreamedBodies [
	"Only the bytes that wait for a handler count, and they come back when it is over."

	| peer go |
	go := Semaphore new.
	server limits maximumBodyBytes: 100000.
	server
		streamsBodies: true;
		onRequest: [ :request |
				request uri lastPathSegment = 'wait' ifTrue: [ go wait ].
				ZnResponse ok: (ZnEntity text: 'done') ].
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/wait') , { ('content-length' -> '20000') } on: 1 endStream: false.
	self waitUntil: [ server connections first runningCount = 1 ].
	self assert: server heldBodyBytes equals: 0.
	self assert: (client post: '/' contents: (ByteArray new: 20000)) isSuccess.
	peer sendData: (ByteArray new: 15000) on: 1 endStream: false.
	self waitUntil: [ server heldBodyBytes = 15000 ].
	go signal.
	self waitUntil: [ server heldBodyBytes = 0 ]
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomForUnreadBodies [
	"The stream ends when its bytes do not fit, and its request does not look as if it had not begun."

	| peer go |
	go := Semaphore new.
	server limits
		maximumBodyBytes: 20000;
		maximumConnectionBodyBytes: 20000.
	server
		streamsBodies: true;
		onRequest: [ :request |
				go wait.
				ZnResponse ok: (ZnEntity text: 'done') ].
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') on: 1 endStream: false.
	peer sendData: (ByteArray new: 15000) on: 1 endStream: false.
	peer sendData: (ByteArray new: 15000) on: 1 endStream: false.
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode enhanceYourCalm.
	go signal.
	self waitUntil: [ server heldBodyBytes = 0 ]
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomIsNotTakenByPromises [
	"The length that a client announces takes nothing from the others."

	| peer |
	server limits maximumBodyBytes: 100000.
	peer := self newPeer.
	1 to: 11 by: 2 do: [ :each |
	peer sendHeaders: (self headersFor: '/') , { ('content-length' -> '20000') } on: each endStream: false ].
	self assert: (client post: '/' contents: 'hello') isSuccess
]

{ #category : 'tests - limits' }
H2ServerTest >> testRoomOfOneConnection [
	"A client that sends its bodies and never ends them does not take all the room either."

	| peer |
	server limits maximumBodyBytes: 100000.
	peer := self newPeer.
	1 to: 11 by: 2 do: [ :each |
			peer sendHeaders: (self headersFor: '/') , { ('content-length' -> '16001') } on: each endStream: false.
			peer sendData: (ByteArray new: 16000) on: each endStream: false ].
	self assert: (peer next: H2ResetFrame) code equals: H2ErrorCode refusedStream.
	self assert: (client post: '/' contents: (ByteArray new: 20000)) isSuccess
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testSession [

	| request cookie |
	server onRequest: [ :each |
			| session |
			session := each session.
			session attributeAt: #count put: (session attributeAt: #count ifAbsent: [ 0 ]) + 1.
			ZnResponse ok: (ZnEntity text: (session attributeAt: #count) asString) ].
	cookie := ((client get: '/') headers at: 'Set-Cookie') copyUpTo: $;.
	request := client request: #GET path: '/'.
	request headers at: 'Cookie' put: cookie.
	self assert: (client execute: request) contents equals: '2'
]

{ #category : 'tests' }
H2ServerTest >> testSlowHandlerHoldsNobody [

	| go slow |
	go := Semaphore new.
	server onRequest: [ :request |
			request uri lastPathSegment = 'slow' ifTrue: [ go wait ].
			ZnResponse ok: (ZnEntity text: request uri pathPrintString) ].
	slow := client getAsync: '/slow'.
	self assert: (client get: '/fast') contents equals: '/fast'.
	go signal.
	self assert: slow value contents equals: '/slow'.
	self assert: server connections size equals: 1
]

{ #category : 'tests' }
H2ServerTest >> testSlowReaderFillsNoMemory [
	"The handler has 100 MB to write, and the client opens no window."

	| peer written |
	written := 0.
	server onRequest: [ :request |
			ZnResponse ok: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
						 | bytes |
						 bytes := ByteArray new: 10000.
						 10000 timesRepeat: [
								 out nextPutAll: bytes.
								 written := written + 10000 ] ]) ].
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') on: 1 endStream: true.
	self waitUntil: [ written > 65535 ].
	(Delay forMilliseconds: 100) wait.
	self assert: written <= (65535 + server limits sendBufferSize + 10000)
]

{ #category : 'tests' }
H2ServerTest >> testSmallAnswerInOnePiece [
	"The end has no frame of its own, for the headers, the body and the end leave together."

	| peer frame |
	server onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'Hello') ].
	peer := self newPeer.
	[
		peer sendHeaders: (self headersFor: '/') on: 1 endStream: true.
		peer next: H2HeadersFrame.
		frame := peer next: H2DataFrame.
		self assert: frame bytes equals: 'Hello' asByteArray.
		self assert: frame isEndOfStream ] ensure: [ peer close ]
]

{ #category : 'tests - end' }
H2ServerTest >> testStopLetsRequestsFinish [

	| go running exchange stopped |
	go := Semaphore new.
	running := Semaphore new.
	server onRequest: [ :request |
			running signal.
			go wait.
			ZnResponse ok: (ZnEntity text: 'done') ].
	exchange := client getAsync: '/'.
	running wait.
	stopped := false.
	[
		server stop.
		stopped := true ] fork.
	(Delay forMilliseconds: 100) wait.
	self deny: stopped.
	self should: [ (H2Client to: server localUrl) get: '/' ] raise: H2TransportError.
	go signal.
	self assert: exchange value contents equals: 'done'.
	self waitUntil: [ stopped ]
]

{ #category : 'tests - end' }
H2ServerTest >> testStopWithinLimit [
	"A handler that does not end cannot hold the server."

	| go exchange |
	go := Semaphore new.
	server limits stopSeconds: 0.1.
	server onRequest: [ :request |
			go wait.
			ZnResponse ok: (ZnEntity text: 'done') ].
	exchange := client postAsync: '/' contents: 'x'.
	(Delay forMilliseconds: 50) wait.
	self assert: [ server stop ] timeToRun < 1 second.
	self should: [ exchange value ] raise: H2StreamEnded.
	go signal
]

{ #category : 'tests' }
H2ServerTest >> testStreamedBodies [
	"The handler answers while the body still comes."

	| exchange next in |
	next := AtomicSharedQueue new.
	server
		streamsBodies: true;
		onRequest: [ :request |
				ZnResponse ok: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
									 | source |
									 source := request entity stream.
									 [ source atEnd ] whileFalse: [
												 out
													 nextPut: 255 - source next;
													 flush ] ]) ].
	exchange := client executeAsync: ((client request: #POST path: '/')
			             entity: (H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
							              3 timesRepeat: [
										              next waitForNewItems.
										              out
											              nextPut: next next;
											              flush ] ]);
			             yourself).
	in := exchange response entity stream.
	#( 1 2 3 ) do: [ :each |
			next nextPut: each.
			self assert: in next equals: 255 - each ].
	self assert: in atEnd
]

{ #category : 'tests - streams' }
H2ServerTest >> testTimeLimitOfARequest [
	"Also for a handler of Zinc."

	server onRequest: [ :request |
			H2CurrentStream value timeLimit: 50.
			(Delay forSeconds: 1) wait.
			ZnResponse ok: (ZnEntity text: 'Too late') ].
	self should: [ client get: '/' ] raise: H2StreamEnded
]

{ #category : 'tests' }
H2ServerTest >> testTrailers [

	| exchange |
	server onRequest: [ :request |
			| sum |
			sum := H2CurrentStream value trailers asZnHeaders at: 'X-Sum'.
			H2CurrentStream value trailersToSend: [ { ('X-Sum' -> sum) } ].
			ZnResponse ok: (ZnEntity text: request contents) ].
	exchange := client exchangeFor: (client request: #POST path: '/' contents: 'abc').
	exchange
		trailers: [ { ('X-Sum' -> 6) } ];
		start.
	self assert: exchange value contents equals: 'abc'.
	self assert: (exchange trailers at: 'X-Sum') equals: '6'
]

{ #category : 'tests - limits' }
H2ServerTest >> testTrickledBody [
	"A client that sends a byte now and then must not keep the room of its body."

	| peer |
	server limits
		stallSeconds: 0.2;
		stallBytes: 5000.
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') on: 1 endStream: false.
	peer sendData: (ByteArray new: 10000) on: 1 endStream: false.
	self waitUntil: [ server heldBodyBytes >= 10000 ].
	self waitUntil: [
			server heldBodyBytes = 0 or: [
					peer sendData: #[ 1 ] on: 1 endStream: false.
					false ] ]
]

{ #category : 'tests - limits' }
H2ServerTest >> testTrickledStream [
	"A handler that reads the body as a stream can talk with its client for a long time, a few bytes at a time."

	| peer |
	server limits
		stallSeconds: 0.2;
		stallBytes: 5000.
	server
		streamsBodies: true;
		onRequest: [ :request | ZnResponse ok: (ZnEntity text: request entity stream upToEnd size asString) ].
	peer := self newPeer.
	peer sendHeaders: (self headersFor: '/') on: 1 endStream: false.
	10 timesRepeat: [
			peer sendData: #[ 1 ] on: 1 endStream: false.
			(Delay forMilliseconds: 50) wait ].
	peer sendData: #[  ] on: 1 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '200'.
	self assert: (peer nextBodyOn: 1) asString equals: '10'
]

{ #category : 'tests - errors' }
H2ServerTest >> testUnknownMethod [

	| peer |
	peer := self newPeer.
	peer sendHeaders: { (':method' -> 'BREW') } , (self headersFor: '/') allButFirst on: 1 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '501'
]

{ #category : 'tests' }
H2ServerTest >> testWrittenAnswerLeavesAtOnce [
	"The headers do not wait for a body that is written piece by piece."

	| peer goOn |
	goOn := Semaphore new.
	server onRequest: [ :request | ZnResponse ok: (H2WritingEntity type: 'text/plain' writing: [ :out | goOn wait ]) ].
	peer := self newPeer.
	[
		peer sendHeaders: (self headersFor: '/') on: 1 endStream: true.
		self assert: (peer nextHeaders includes: ':status' -> '200') ] ensure: [
			goOn signal.
			peer close ]
]

{ #category : 'tests - errors' }
H2ServerTest >> testWrongGzip [

	| peer |
	peer := self newPeer.
	peer
		sendHeaders: (self headersFor: '/') , {
				('content-encoding' -> 'gzip').
				('content-type' -> 'text/plain') }
		on: 1
		endStream: false.
	peer sendData: #[ 31 139 8 0 9 9 9 9 9 9 9 9 9 9 9 9 ] on: 1 endStream: true.
	self assert: peer nextHeaders first equals: ':status' -> '400'
]

{ #category : 'tests - Zinc' }
H2ServerTest >> testZincDelegate [
	"The delegate of ZnServer answers the same over both protocols."

	| zinc |
	server delegate: ZnDefaultServerDelegate new.
	zinc := (ZnServer on: 0)
		        bindingAddress: NetNameResolver loopBackAddress;
		        start;
		        yourself.
	[
		self waitUntil: [ zinc isRunning ].
		#( '/welcome' '/bytes/100' '/unicode' '/favicon.ico' '/form-test-1?input-field=1' '/nothing-here' ) do: [ :each |
				| one other |
				one := client get: each.
				other := ZnClient new
					         get: zinc localUrl asString , each allButFirst;
					         response.
				self assert: one code equals: other code.
				self assert: one contentType equals: other contentType.
				self assert: one contentLength equals: other contentLength.
				self assert: one contents equals: other contents ] ] ensure: [ zinc stop ]
]

{ #category : 'helpers' }
H2ServerTest >> waitUntil: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 5000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	self assert: aBlock value
]
