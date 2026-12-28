"
I test H2Server with a client that speaks HTTP/1.1, the one of Zinc, beside one that speaks HTTP/2.

"
Class {
	#name : 'H1ServerTest',
	#superclass : 'H2ServerTest',
	#instVars : [
		'oldClient'
	],
	#category : 'HTTP2-Tests-Server',
	#package : 'HTTP2-Tests',
	#tag : 'Server'
}

{ #category : 'helpers' }
H1ServerTest >> newOldClient [

	^ ZnClient new
		  url: server localUrl;
		  timeout: 5;
		  numberOfRetries: 0;
		  yourself
]

{ #category : 'helpers' }
H1ServerTest >> noAnswer [
	"What the client signals when the connection ends before an answer. Some versions of Zinc then read an empty first line."

	^ ConnectionClosed , NetworkError , ZnUnknownHttpVersion
]

{ #category : 'helpers' }
H1ServerTest >> post: aByteArray [
	"Answers the code of the answer. The server closes a connection whose body it did not read."

	| other |
	other := self newOldClient.
	^ [
		  other
			  entity: (ZnEntity bytes: aByteArray);
			  post.
		  other response code ] ensure: [ other close ]
]

{ #category : 'running' }
H1ServerTest >> setUp [

	super setUp.
	oldClient := self newOldClient
]

{ #category : 'running' }
H1ServerTest >> tearDown [

	oldClient close.
	super tearDown
]

{ #category : 'tests' }
H1ServerTest >> testAnswersWithoutEntity [
	"The next answer never becomes the body of the one before. The 205 comes last: it has a body of no bytes, and in Pharo 12 a client socket that reads no bytes takes its connection for closed."

	server onRequest: [ :request |
			| code response |
			code := request uri firstPathSegment asInteger.
			response := ZnResponse ok: (ZnEntity text: 'Hello').
			code = 200 ifFalse: [ response statusLine: (ZnStatusLine code: code) ].
			response ].
	#( 200 204 304 200 205 ) do: [ :code |
			oldClient get: server localUrl asString , code asString.
			self assert: oldClient response code equals: code.
			code = 200 ifTrue: [ self assert: oldClient contents equals: 'Hello' ] ].
	self assert: server connections size equals: 1
]

{ #category : 'tests - limits' }
H1ServerTest >> testBodyThatNeverFits [

	server limits maximumBodyBytes: 100000.
	self assert: (self post: (ByteArray new: 90000)) equals: 413.
	self assert: (self post: (ByteArray new: 20000)) equals: 200.
	self assert: server heldBodyBytes equals: 0
]

{ #category : 'tests - errors' }
H1ServerTest >> testHandlerFails [

	server onRequest: [ :request | 1 / 0 ].
	oldClient get.
	self assert: oldClient response code equals: 500.
	server onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'better') ].
	self assert: oldClient get equals: 'better'
]

{ #category : 'tests - end' }
H1ServerTest >> testMaximumConnections [
	"The connections of both protocols count together."

	server limits maximumConnections: 1.
	client get: '/'.
	self should: [ self post: #[ 1 ] ] raise: self noAnswer.
	client close.
	self waitUntil: [ server connections isEmpty ].
	self assert: (self post: #[ 1 ]) equals: 200
]

{ #category : 'tests - end' }
H1ServerTest >> testNoProcessIsLeft [

	| count |
	count := [ Process allSubInstances count: [ :each | (each name beginsWith: 'HTTP/') and: [ each isTerminated not ] ] ].
	oldClient get.
	self assert: server connections size equals: 1.
	server stop.
	self waitUntil: [ count value = 0 ].
	self assertEmpty: server connections
]

{ #category : 'tests - streams' }
H1ServerTest >> testOnStream [
	"The block gets the stream before the body has come, and no Zinc takes part."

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
	oldClient
		entity: (ZnEntity bytes: #[ 1 2 3 ]);
		post.
	self assert: (oldClient response headers at: 'X-Path') equals: '/'.
	self assert: oldClient contents equals: #[ 3 2 1 ]
]

{ #category : 'tests' }
H1ServerTest >> testSameAnswers [
	"Both protocols on one port, one after the other and at the same time."

	server delegate: ZnDefaultServerDelegate new.
	#( '/welcome' '/bytes/100' '/unicode' '/favicon.ico' '/form-test-1?input-field=1' '/nothing-here' ) do: [ :each |
			| one other |
			one := client get: each.
			other := oldClient
				         get: server localUrl asString , each allButFirst;
				         response.
			self assert: other code equals: one code.
			self assert: other contentType equals: one contentType.
			self assert: other contentLength equals: one contentLength.
			self assert: other contents equals: one contents ].
	self assert: server connections size equals: 2
]

{ #category : 'tests - Zinc' }
H1ServerTest >> testSession [
	"The client of Zinc keeps the cookie."

	server onRequest: [ :each |
			| session |
			session := each session.
			session attributeAt: #count put: (session attributeAt: #count ifAbsent: [ 0 ]) + 1.
			ZnResponse ok: (ZnEntity text: (session attributeAt: #count) asString) ].
	self assert: oldClient get equals: '1'.
	self assert: oldClient get equals: '2'
]

{ #category : 'tests - end' }
H1ServerTest >> testStopLetsRequestsFinish [

	| go running answer |
	go := Semaphore new.
	running := Semaphore new.
	server onRequest: [ :request |
			running signal.
			go wait.
			ZnResponse ok: (ZnEntity text: 'done') ].
	[ answer := oldClient get ] fork.
	running wait.
	[ server stop ] fork.
	(Delay forMilliseconds: 100) wait.
	self assert: answer isNil.
	go signal.
	self waitUntil: [ answer isNotNil ].
	self assert: answer equals: 'done'.
	self assert: (oldClient response headers at: 'Connection') equals: 'close'
]

{ #category : 'tests' }
H1ServerTest >> testStreamedBodies [

	server
		streamsBodies: true;
		onRequest: [ :request | ZnResponse ok: (ZnEntity text: request entity stream upToEnd size asString) ].
	oldClient
		entity: (ZnEntity bytes: (ByteArray new: 300000));
		post.
	self assert: oldClient response contents equals: '300000'
]

{ #category : 'tests - streams' }
H1ServerTest >> testTimeLimitOfARequest [

	server onRequest: [ :request |
			H2CurrentStream value timeLimit: 50.
			(Delay forSeconds: 1) wait.
			ZnResponse ok: (ZnEntity text: 'Too late') ].
	self assert: [
			[
				oldClient get.
				self assert: oldClient response code >= 500 ]
				on: self noAnswer
				do: [ :error | nil ] ] timeToRun < 800 milliSeconds
]
