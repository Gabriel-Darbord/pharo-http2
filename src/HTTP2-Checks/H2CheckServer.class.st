"
I am the server that other programs are run against, on this machine only. checks/run.sh starts me in an image of my own:

	H2CheckServer runWithCertificate: 'server.pem' key: 'server.key'

I listen on four free ports, and say which: HTTP/2 without TLS, HTTP/2 with TLS, HTTP/1.1 through Zinc, to compare, and HTTP/2 whose handlers get whole bodies, as H2Server does it by default. All have the same answers:

- /echo: the body and the headers and trailers that begin with x-, as they came, while they still come. With the header x-abort-after the stream is reset after so many bytes;
- /slow: a small answer after 20 ms;
- /bytes/1000: so many bytes, written in pieces;
- /limits?stream=10&connection=70000: the windows for the connections that come after this request;
- /state: what I hold at the moment, for a program that looks for leaks;
- anything else: Hello, after the whole request. h2spec needs that: an answer that comes before the mistake it makes would hide what I say about the mistake.

I am made for checks only: a stranger could use /limits to do harm.
"
Class {
	#name : 'H2CheckServer',
	#superclass : 'Object',
	#instVars : [
		'plainServer',
		'secureServer',
		'zincServer',
		'wholeServer'
	],
	#category : 'HTTP2-Checks-Server',
	#package : 'HTTP2-Checks',
	#tag : 'Server'
}

{ #category : 'instance creation' }
H2CheckServer class >> certificate: aFileName key: otherFileName [

	^ self new
		  initializeCertificate: aFileName key: otherFileName;
		  yourself
]

{ #category : 'running' }
H2CheckServer class >> runWithCertificate: aFileName key: otherFileName [
	"Does not return: the program that started this image ends it. The log events of Zinc are printed for nobody, for a stranger must not make that fail either."

	| server |
	ZnLogEvent announcer when: ZnServerLogEvent do: [ :event | event printString ] for: self.
	server := (self certificate: aFileName key: otherFileName) start.
	Stdio stdout
		<< server portsText;
		lf;
		flush.
	Semaphore new wait
]

{ #category : 'answers' }
H2CheckServer >> bytes: count [

	| piece entity |
	piece := ByteArray new: 65536.
	entity := H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out |
			          | rest |
			          rest := count.
			          [ rest > 0 ] whileTrue: [
					          out next: (rest min: piece size) putAll: piece startingAt: 1.
					          rest := rest - piece size ] ].
	^ ZnResponse ok: (entity
			   contentLength: count;
			   yourself)
]

{ #category : 'answers' }
H2CheckServer >> changeLimits: aZnUrl [

	| limits |
	limits := self newLimits.
	limits
		streamWindow: (aZnUrl queryAt: 'stream') asInteger;
		connectionWindow: (aZnUrl queryAt: 'connection') asInteger.
	self http2Servers do: [ :each | each limits: limits ].
	^ self hello
]

{ #category : 'private' }
H2CheckServer >> copyBodyOf: aZnRequest from: aStream to: out [

	| rest bytes count |
	rest := (aZnRequest headers at: 'X-Abort-After' ifAbsent: [ '-1' ]) asInteger.
	bytes := ByteArray new: 16384.
	[
		| wanted |
		wanted := rest < 0
			          ifTrue: [ bytes size ]
			          ifFalse: [ bytes size min: rest ].
		(count := aStream readInto: bytes startingAt: 1 count: wanted) > 0 ] whileTrue: [
			out
				next: count putAll: bytes startingAt: 1;
				flush.
			rest := rest - count ].
	(aZnRequest headers includesKey: 'X-Abort-After') ifTrue: [ aStream cancel ]
]

{ #category : 'answers' }
H2CheckServer >> echo: aZnRequest [
	"Zinc puts the address of the client into a header of its own."

	| stream response |
	stream := H2CurrentStream value.
	stream trailersToSend: [
		stream trailers ifNil: [ #(  ) ] ifNotNil: [ :trailers | trailers fields collect: [ :each | each asAssociation ] ] ].
	response := ZnResponse ok:
		            (H2WritingEntity
			             type: ZnMimeType applicationOctetStream
			             writing: [ :out | self copyBodyOf: aZnRequest from: stream to: out ]).
	aZnRequest headers removeKey: ZnConstants remoteAddressHeader ifAbsent: [ ].
	aZnRequest headers keysAndValuesDo: [ :name :value | (name beginsWith: 'X-') ifTrue: [ response headers at: name put: value ] ].
	^ response
]

{ #category : 'answers' }
H2CheckServer >> handleRequest: aZnRequest [
	"Zinc and H2Server send this to their delegate."

	| segments |
	segments := aZnRequest uri pathSegments , #( '' '' ).
	^ (self routes at: segments first ifAbsent: [ [ :each | self helloAfter: each ] ]) cull: aZnRequest cull: segments second
]

{ #category : 'answers' }
H2CheckServer >> hello [

	^ ZnResponse ok: (ZnEntity text: 'Hello')
]

{ #category : 'answers' }
H2CheckServer >> helloAfter: aZnRequest [
	"Reads the request to its end first. The handlers run before the body has come, but Zinc has no stream of ours."

	H2CurrentStream value ifNotNil: [ :stream |
			| bytes |
			bytes := ByteArray new: 16384.
			[ stream atEnd ] whileFalse: [ stream readInto: bytes startingAt: 1 count: bytes size ] ].
	^ self hello
]

{ #category : 'accessing' }
H2CheckServer >> http2Servers [

	^ {
		  plainServer.
		  secureServer.
		  wholeServer }
]

{ #category : 'initialization' }
H2CheckServer >> initializeCertificate: aFileName key: otherFileName [

	self initialize.
	plainServer := (H2Server on: 0)
		               streamsBodies: true;
		               yourself.
	secureServer := (H2Server on: 0 certificate: aFileName key: otherFileName)
		                streamsBodies: true;
		                yourself.
	wholeServer := H2Server on: 0.
	zincServer := ZnServer on: 0.
	zincServer maximumNumberOfConcurrentConnections: 1000.
	self http2Servers do: [ :each | each limits: self newLimits ].
	self servers do: [ :each |
			each
				bindingAddress: NetNameResolver loopBackAddress;
				delegate: self ]
]

{ #category : 'initialization' }
H2CheckServer >> newLimits [
	"Many connections at the same time are not what is checked."

	^ H2ServerLimits new
		  maximumConnections: 1000;
		  yourself
]

{ #category : 'accessing' }
H2CheckServer >> portsText [

	^ 'listening plain={1} tls={2} whole={3} zinc={4}' format: (self servers collect: [ :each | each port ])
]

{ #category : 'answers' }
H2CheckServer >> routes [
	"The blocks get the request and the second part of its path."

	^ {
		  ('echo' -> [ :request | self echo: request ]).
		  ('slow' -> [ self slow ]).
		  ('bytes' -> [ :request :count | self bytes: count asInteger ]).
		  ('limits' -> [ :request | self changeLimits: request uri ]).
		  ('state' -> [ self state ]) } asDictionary
]

{ #category : 'accessing' }
H2CheckServer >> servers [

	^ self http2Servers copyWith: zincServer
]

{ #category : 'answers' }
H2CheckServer >> slow [

	(Delay forMilliseconds: 20) wait.
	^ self hello
]

{ #category : 'running' }
H2CheckServer >> start [

	self servers do: [ :each |
			each start.
			[ each isRunning ] whileFalse: [ (Delay forMilliseconds: 10) wait ] ]
]

{ #category : 'answers' }
H2CheckServer >> state [

	| connections |
	connections := self http2Servers flatCollect: [ :each | each connections ].
	^ ZnResponse ok: (ZnEntity json: (STONJSON toString: {
					    ('memory' -> H2CheckMemory used).
					    ('connections' -> connections size).
					    ('streams' -> (connections inject: 0 into: [ :sum :each | sum + each streams size ])).
					    ('processes' -> H2CheckMemory processCount) } asDictionary))
]

{ #category : 'running' }
H2CheckServer >> stop [

	self http2Servers do: [ :each | each stopNow ].
	zincServer stop
]
