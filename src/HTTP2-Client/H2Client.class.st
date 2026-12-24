"
I speak HTTP/2 with one server. All my requests share one connection, from however many processes they come.

	client := H2Client to: 'https://example.com'.
	[ (client get: '/') contents ] ensure: [ client close ]

Several requests at the same time need no process of their own:

	answers := (1 to: 50) collect: [ :i | client getAsync: '/items/' , i asString ].
	answers collect: [ :each | each value contents ]

Requests, answers and entities are those of Zinc. The messages that end in Async: answer an H2Exchange at once, the others wait for a ZnResponse. A status such as 404 is an answer and no error.

Any ZnRequest will do:

	client execute: ((ZnRequest post: 'https://example.com/items') entity: (ZnEntity json: '{}'); yourself)

I connect with the first request. When the connection ends I make a new one with the next request.

The scheme http stands for HTTP/2 without TLS, for a server that is known to speak it. I do not ask whether it does (RFC 9113, 3.3).

#timeout: is how many seconds the server can do nothing while I wait for it, 30 at first. #timeLimit: is for a whole exchange, and there is none at first. I follow no redirect, keep no cookies and use no proxy.
"
Class {
	#name : 'H2Client',
	#superclass : 'Object',
	#instVars : [
		'url',
		'headers',
		'limits',
		'timeout',
		'timeLimit',
		'connection',
		'mutex',
		'connects',
		'connectError',
		'log'
	],
	#category : 'HTTP2-Client',
	#package : 'HTTP2-Client'
}

{ #category : 'instance creation' }
H2Client class >> to: aUrl [
	"The path of the URL, if any, is where the paths of the requests start from."

	^ self basicNew initializeUrl: aUrl asZnUrl
]

{ #category : 'private' }
H2Client >> checkOriginOf: aZnRequest [
	"A connection belongs to one server. A secret must not go to another one by mistake."

	| other |
	other := aZnRequest uri.
	other hasHost ifFalse: [ ^ self ].
	(other schemeOrDefault = url schemeOrDefault and: [
		 (other host sameAs: url host) and: [ other portOrDefault = url portOrDefault ] ]) ifFalse: [
		self error: ('This client speaks with {1} only' format: { url authority }) ]
]

{ #category : 'closing' }
H2Client >> close [
	"The requests on their way still get their answers. Does not wait for them. A later request makes a new connection."

	connection ifNotNil: [ connection drain ]
]

{ #category : 'closing' }
H2Client >> closeNow [
	"The requests on their way fail."

	connection ifNotNil: [ connection stop ]
]

{ #category : 'connecting' }
H2Client >> connect [
	"The others see the connection only when it has started."

	| transport new |
	connectError := nil.
	transport := [ self openTransport ]
		             on: H2Error
		             do: [ :error |
				             connectError := error.
				             connects := connects + 1.
				             error pass ].
	new := H2ClientConnection on: transport limits: limits.
	new
		log: log;
		startAt: Processor lowIOPriority.
	connection := new.
	connects := connects + 1
]

{ #category : 'accessing' }
H2Client >> connection [
	"The H2ClientConnection in use, or the last one. nil before the first request."

	^ connection
]

{ #category : 'requests' }
H2Client >> delete: aPath [

	^ self execute: (self request: #DELETE path: aPath)
]

{ #category : 'private' }
H2Client >> entityFor: anObject [

	^ (anObject isString or: [ anObject isKindOf: ByteArray ])
		  ifTrue: [ ZnEntity with: anObject ]
		  ifFalse: [ anObject ]
]

{ #category : 'requests' }
H2Client >> exchangeFor: aZnRequest [
	"An H2Exchange that has not started, so that it can get what only it needs, such as #trailers: or #timeLimit:. Send #start to it."

	self checkOriginOf: aZnRequest.
	headers keysAndValuesDo: [ :name :value | aZnRequest headers at: name ifAbsent: [ aZnRequest headers at: name put: value ] ].
	^ (H2Exchange client: self request: aZnRequest)
		  timeLimit: timeLimit;
		  yourself
]

{ #category : 'requests' }
H2Client >> execute: aZnRequest [
	"Waits for the whole answer, a ZnResponse."

	^ (self executeAsync: aZnRequest) value
]

{ #category : 'requests' }
H2Client >> executeAsync: aZnRequest [
	"Answers an H2Exchange as soon as the request is on its way. A large body is written by another process."

	^ (self exchangeFor: aZnRequest) start
]

{ #category : 'requests' }
H2Client >> get: aPath [

	^ (self getAsync: aPath) value
]

{ #category : 'requests' }
H2Client >> getAsync: aPath [

	^ self executeAsync: (self request: #GET path: aPath)
]

{ #category : 'requests' }
H2Client >> head: aPath [

	^ self execute: (self request: #HEAD path: aPath)
]

{ #category : 'accessing' }
H2Client >> headerAt: aName put: aValue [
	"A header for all requests that do not have it."

	headers at: aName put: aValue
]

{ #category : 'initialization' }
H2Client >> initialize [

	super initialize.
	mutex := H2Lock new.
	headers := OrderedDictionary new.
	connects := 0.
	timeout := 30.
	limits := H2Limits new
		          keepAliveSeconds: 15;
		          yourself
]

{ #category : 'initialization' }
H2Client >> initializeUrl: aZnUrl [

	self initialize.
	(aZnUrl isAbsolute and: [ aZnUrl isHttp or: [ aZnUrl isHttps ] ]) ifFalse: [
		self error: 'The URL of a server starts with https:// or http://' ].
	url := aZnUrl
]

{ #category : 'connecting' }
H2Client >> isConnected [
	"Whether the connection takes requests."

	^ connection isNotNil and: [ connection isDraining not ]
]

{ #category : 'accessing' }
H2Client >> limits [
	"What the server may ask of this image, an H2Limits. Changes count for the next connection."

	^ limits
]

{ #category : 'accessing' }
H2Client >> limits: anH2Limits [

	limits := anH2Limits
]

{ #category : 'accessing' }
H2Client >> log [

	^ log
]

{ #category : 'accessing' }
H2Client >> log: aFrameLog [
	"An H2FrameLog, or nil."

	log := aFrameLog.
	connection ifNotNil: [ connection log: aFrameLog ]
]

{ #category : 'connecting' }
H2Client >> newStream [
	"On the connection in use, or on a new one when that one takes no more. A server that never speaks HTTP/2, or that ends each connection at once, is not asked for ever."

	H2Exchange maximumAttempts timesRepeat: [
			| current |
			current := self openConnection.
			[ ^ current newStream ]
				on: H2StreamEnded
				do: [ :error | current hasFailedToStart ifTrue: [ current failure signalAgain ] ] ].
	^ (H2StreamEnded unprocessedCode: H2ErrorCode refusedStream text: 'The server ends each connection at once') signal
]

{ #category : 'connecting' }
H2Client >> openConnection [
	"One process connects. Those that waited for it share what comes of it, an error too."

	| before |
	self isConnected ifTrue: [ ^ connection ].
	before := connects.
	^ mutex critical: [
			  self isConnected ifFalse: [
					  (connects > before and: [ connectError isNotNil ]) ifTrue: [ connectError signalAgain ].
					  self connect ].
			  connection ]
]

{ #category : 'connecting' }
H2Client >> openTransport [

	^ H2SocketTransport connectTo: url host port: url portOrDefault within: (timeout ifNil: [ limits handshakeSeconds ])
]

{ #category : 'requests' }
H2Client >> post: aPath contents: anObject [

	^ (self postAsync: aPath contents: anObject) value
]

{ #category : 'requests' }
H2Client >> postAsync: aPath contents: anObject [
	"The body is a ZnEntity, a String or a ByteArray."

	^ self executeAsync: (self request: #POST path: aPath contents: anObject)
]

{ #category : 'printing' }
H2Client >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: url;
		nextPut: $)
]

{ #category : 'requests' }
H2Client >> put: aPath contents: anObject [

	^ self execute: (self request: #PUT path: aPath contents: anObject)
]

{ #category : 'requests' }
H2Client >> request: aMethod path: aPath [
	"A ZnRequest that #execute: and #executeAsync: take."

	^ ZnRequest method: aMethod url: (url withRelativeReference: aPath)
]

{ #category : 'requests' }
H2Client >> request: aMethod path: aPath contents: anObject [

	^ (self request: aMethod path: aPath)
		  entity: (self entityFor: anObject);
		  yourself
]

{ #category : 'accessing' }
H2Client >> timeLimit [

	^ timeLimit
]

{ #category : 'accessing' }
H2Client >> timeLimit: seconds [
	"How long one exchange can take, from its start to the end of its answer. nil for no limit."

	timeLimit := seconds
]

{ #category : 'accessing' }
H2Client >> timeout [

	^ timeout
]

{ #category : 'accessing' }
H2Client >> timeout: seconds [
	"How long the server can do nothing while I wait for it. It is also the time to connect. nil for no limit."

	timeout := seconds
]

{ #category : 'accessing' }
H2Client >> url [

	^ url
]
