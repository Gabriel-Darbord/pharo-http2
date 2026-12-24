"
I am an HTTP/2 server. I am a Zinc server too: the delegates, the authenticators, the sessions, the options and the log events of Zinc work with me, and so does a handler that was written for ZnServer. Only the connections speak another protocol.

	server := H2Server on: 8080.
	server onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'Hello ', request uri lastPathSegment asString) ].
	server start.
	(H2Client to: 'http://localhost:8080') get: '/you'.
	server stop

Without a certificate I speak HTTP/2 with clients that know it beforehand (h2c). Browsers never do. They need TLS:

	H2Server on: 8443 certificate: 'server.pem' key: 'server.key'

Both files are PEM. The first one has the certificate of the server, then those between it and its authority. When the files change, new connections get the new certificate. A client that does not ask for HTTP/2 is refused.

Each request runs in a process of its own, so a slow one does not hold the others, not even those of the same connection.

A handler gets the whole body, as with ZnServer. With streamsBodies: true it runs as soon as the headers are here, and the entity is a ZnStreamingEntity. For an answer that is written piece by piece, use an H2WritingEntity. For trailers, see H2CurrentStream.

#stop lets the running requests finish, and #stopNow does not. My limits are an H2ServerLimits.
"
Class {
	#name : 'H2Server',
	#superclass : 'ZnMultiThreadedServer',
	#instVars : [
		'limits',
		'connections',
		'connectionsLock',
		'budget',
		'log',
		'streamsBodies',
		'tlsSettings'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'instance creation' }
H2Server class >> on: anInteger certificate: aFileReferenceOrString key: anotherFileReferenceOrString [
	"With TLS. Both files are PEM. The first one holds the certificate, then those between it and its authority."

	^ (self on: anInteger)
		  tlsSettings: (H2ServerTLSSettings new
				   certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString;
				   yourself);
		  yourself
]

{ #category : 'requests' }
H2Server >> codeFor: anException [
	"What cannot be read is the mistake of the client, for the rest see here."

	^ {
		  (ZnEntityTooLarge -> 413).
		  (ZnUnknownHttpMethod -> 501).
		  (H2NoRoom -> 503) } detect: [ :each | each key handles: anException ] ifFound: [ :each | each value ] ifNone: [ 400 ]
]

{ #category : 'connections' }
H2Server >> connectionIsOver: aConnection [

	connectionsLock critical: [ connections remove: aConnection ifAbsent: [ ] ].
	self logConnectionClosed: aConnection transport
]

{ #category : 'accessing' }
H2Server >> connections [
	"The H2ServerConnections that are open now."

	^ connectionsLock critical: [ connections asArray ]
]

{ #category : 'starting and stopping' }
H2Server >> endConnectionsWithin: seconds [

	| start open |
	start := Time millisecondClockValue.
	open := self connections.
	open do: [ :each | each drain ].
	open do: [ :each | each waitUntilOver: (seconds * 1000 - (Time millisecondsSince: start) max: 0) ].
	open do: [ :each | each stop ]
]

{ #category : 'requests' }
H2Server >> handleStream: aStream [
	"Whatever happens, the stream ends. My connection sends this in a process of its own for each request."

	[
		[ H2CurrentStream value: aStream during: [ self withDynamicVariablesDo: [ self executeOneRequestResponseOn: aStream ] ] ]
			on: Error
			do: [ :error |
					self debugMode ifTrue: [ error pass ].
					self logServerHandlerError: error ] ] ensure: [ aStream endUnfinished ]
]

{ #category : 'connections' }
H2Server >> handlerPriority [

	^ Processor userInterruptPriority
]

{ #category : 'initialization' }
H2Server >> initialize [

	super initialize.
	limits := H2ServerLimits new.
	connections := OrderedCollection new.
	connectionsLock := H2Lock new.
	budget := H2Budget new.
	streamsBodies := false
]

{ #category : 'accessing' }
H2Server >> limits [
	"What strangers may ask of this image, an H2ServerLimits. Changes count for new connections."

	^ limits
]

{ #category : 'accessing' }
H2Server >> limits: anH2ServerLimits [

	limits := anH2ServerLimits
]

{ #category : 'accessing' }
H2Server >> log [

	^ log
]

{ #category : 'accessing' }
H2Server >> log: aFrameLog [
	"An H2FrameLog, or nil. It is another log than that of Zinc: it shows frames."

	log := aFrameLog.
	self connections do: [ :each | each log: aFrameLog ]
]

{ #category : 'private - logging' }
H2Server >> logConnectionClosed: aTransport [
	"Zinc cannot print this event without an address."

	logLevel < 3 ifTrue: [ ^ self ].
	aTransport remoteAddress ifNotNil: [ :address |
			(self newLogEvent: ZnServerConnectionClosedEvent)
				address: address;
				emit ]
]

{ #category : 'starting and stopping' }
H2Server >> makeRoomForSockets [
	"A socket takes three of the semaphores that the VM can signal, and the VM has room for 256 of them at first. Pharo makes room 20 at a time, hence the last number."

	| count sockets |
	sockets := limits maximumConnections + 1.
	count := (Smalltalk externalObjects count: [ :each | each isNotNil ]) + (sockets * 3) + 20.
	Smalltalk vm maxExternalSemaphores ifNotNil: [ :size |
		size < count ifTrue: [ Smalltalk vm maxExternalSemaphoresSilently: (count min: 65535) ] ]
]

{ #category : 'request handling' }
H2Server >> noteFailureOf: aSocket because: anError [
	"The rest of the image holds so many sockets that this one finds no room. Pharo makes some in the background, and the client waits."

	{
		aSocket semaphore.
		aSocket readSemaphore.
		aSocket writeSemaphore } do: [ :each | each ifNotNil: [ Smalltalk unregisterExternalObject: each ] ].
	self logServerReadError: anError.
	(Delay forMilliseconds: 100) wait
]

{ #category : 'accessing' }
H2Server >> onRequest: aBlock [
	"The block gets a ZnRequest and answers a ZnResponse. The same as #onRequestRespond:."

	self onRequestRespond: aBlock
]

{ #category : 'request handling' }
H2Server >> readRequest: aStream timing: aTiming [
	"The variable is for the Zinc of Pharo 13 and 14. The one of Pharo 15 looks at the options of its server."

	| request start |
	start := Time millisecondClockValue.
	request := ZnMaximumNumberOfDictionaryEntries
		           value: self maximumNumberOfDictionaryEntries
		           during: [ self withDefaultCharacterEncoderDo: [ self requestFrom: aStream ] ].
	aTiming requestDuration: (self logRequestRead: request started: start).
	^ request
]

{ #category : 'request handling' }
H2Server >> readRequestSafely: aStream timing: aTiming [
	"Answers nil when there is nothing to handle: the client has left, or it has got an answer because its request cannot be read."

	^ [ self readRequest: aStream timing: aTiming ]
		  on: Error
		  do: [ :error |
				  self logServerReadError: error.
				  self writeResponseBad: error on: aStream timing: aTiming.
				  nil ]
]

{ #category : 'room for bodies' }
H2Server >> releaseRoomOf: aStream [

	budget giveBack: aStream reservedSize.
	aStream reservedSize: 0
]

{ #category : 'requests' }
H2Server >> requestFrom: aStream [

	| request reader |
	request := aStream request asZnRequest.
	aStream connection transport peerAddress ifNotNil: [ :address | request headers at: ZnConstants remoteAddressHeader put: address ].
	reader := H2EntityReader on: aStream.
	streamsBodies
		ifTrue: [ reader streamInto: request ]
		ifFalse: [ reader readInto: request ].
	^ request
]

{ #category : 'room for bodies' }
H2Server >> reserveMoreRoomFor: aStream [
	"A body whose length nobody said grows. A handler that reads its body itself does not keep it."

	streamsBodies ifTrue: [ ^ self ].
	(budget take: limits streamWindow within: limits maximumBodyBytes) ifFalse: [ H2NoRoom signal ].
	aStream reservedSize: aStream reservedSize + limits streamWindow
]

{ #category : 'room for bodies' }
H2Server >> reserveRoomFor: aStream [
	"For the bytes that its body can take in memory. Answers false when too many requests hold bytes already."

	| count isEnough |
	count := self roomFor: aStream.
	isEnough := budget take: count within: limits maximumBodyBytes.
	isEnough ifTrue: [ aStream reservedSize: count ].
	^ isEnough
]

{ #category : 'room for bodies' }
H2Server >> roomFor: aStream [
	"Zinc makes the whole array of a body with a known length at once. What a compressed body becomes is not known."

	| length |
	aStream isWithoutBody ifTrue: [ ^ 0 ].
	length := aStream request contentLength ifNil: [ limits streamWindow ].
	streamsBodies ifTrue: [ ^ length min: limits streamWindow ].
	aStream request isCompressed ifTrue: [ length := SmallInteger maxVal ].
	^ length min: (self localOptions at: #maximumEntitySize)
]

{ #category : 'accessing' }
H2Server >> scheme [

	^ tlsSettings ifNil: [ super scheme ] ifNotNil: [ #https ]
]

{ #category : 'connections' }
H2Server >> serve: aSocket [
	"Reading and writing go before the handlers, and those before the user of the image."

	| connection transport |
	self connections size >= limits maximumConnections ifTrue: [ ^ aSocket destroy ].
	transport := [ self transportOn: aSocket ]
		             on: H2TransportError
		             do: [ :error |
				             self logServerReadError: error.
				             ^ aSocket destroy ].
	connection := H2ServerConnection on: transport limits: limits.
	connection
		server: self;
		log: log.
	connectionsLock critical: [ connections add: connection ].
	connection startAt: Processor lowIOPriority
]

{ #category : 'request handling' }
H2Server >> serveConnectionsOn: listeningSocket [
	"My own accept, for that of Socket collects the garbage of the whole image when a client has already left."

	| socket |
	listeningSocket waitForConnectionFor: self acceptWaitTimeout ifClosed: [ ^ self ] ifTimedOut: [ ^ self noteAcceptWaitTimedOut ].
	socket := Socket basicNew.
	[ socket acceptFrom: listeningSocket ]
		on: Error
		do: [ :error | ^ self noteFailureOf: socket because: error ].
	socket isValid ifFalse: [ ^ self ].
	self logConnectionAccepted: socket.
	self serve: socket
]

{ #category : 'public' }
H2Server >> start [
	"A wrong certificate is told here, and not to the first client."

	tlsSettings ifNotNil: [ tlsSettings context ].
	self makeRoomForSockets.
	super start
]

{ #category : 'public' }
H2Server >> stop: aBoolean [
	"Takes no new connection and no new request, and lets the running ones finish within the time of my limits. Then the rest ends."

	self isRunning ifFalse: [ ^ self ].
	process terminate.
	process := nil.
	aBoolean ifTrue: [ self unregister ].
	self endConnectionsWithin: limits stopSeconds.
	self closeDelegate.
	self logStopped
]

{ #category : 'starting and stopping' }
H2Server >> stopNow [
	"The running requests fail."

	self connections do: [ :each | each stop ].
	self stop
]

{ #category : 'accessing' }
H2Server >> streamsBodies [

	^ streamsBodies
]

{ #category : 'accessing' }
H2Server >> streamsBodies: aBoolean [
	"With true, a handler starts before the body has come, and its entity is a ZnStreamingEntity."

	streamsBodies := aBoolean
]

{ #category : 'options' }
H2Server >> tlsSettings [
	"An H2ServerTLSSettings, or nil for a server without TLS."

	^ tlsSettings
]

{ #category : 'options' }
H2Server >> tlsSettings: anH2ServerTLSSettings [
	"Counts for new connections. nil turns TLS off."

	tlsSettings := anH2ServerTLSSettings
]

{ #category : 'connections' }
H2Server >> transportOn: aSocket [

	| transport |
	transport := H2SocketTransport on: aSocket.
	^ tlsSettings ifNil: [ transport ] ifNotNil: [ :settings | H2TLSTransport on: transport session: settings context newSession ]
]

{ #category : 'request handling' }
H2Server >> write: aZnResponse on: aStream [
	"An answer to HEAD never has a body, an error does not either."

	aStream request method = 'HEAD' ifTrue: [ aZnResponse clearEntity ].
	(self writerFor: aZnResponse) writeOn: aStream
]

{ #category : 'request handling' }
H2Server >> writeResponse: aZnResponse on: aStream timing: aTiming [
	"Headers that break a rule are found before the first byte goes out."

	| start |
	start := Time millisecondClockValue.
	self withDefaultCharacterEncoderDo: [
			[ self write: aZnResponse on: aStream ]
				on: H2MalformedMessage
				do: [ :error |
						aStream isAnswered ifTrue: [ error pass ].
						self logServerHandlerError: error.
						self write: (ZnResponse serverError: 'The answer breaks a rule of HTTP') on: aStream ] ].
	aTiming responseDuration: (self logResponseWritten: aZnResponse started: start)
]

{ #category : 'private' }
H2Server >> writeResponseBad: anException on: aStream timing: aTiming [

	self
		writeResponseSafely: (ZnResponse new
				 statusLine: (ZnStatusLine code: (self codeFor: anException));
				 headers: ZnHeaders defaultResponseHeaders;
				 entity: (ZnEntity text: anException description);
				 yourself)
		on: aStream
		timing: aTiming
]

{ #category : 'request handling' }
H2Server >> writeResponseSafely: aZnResponse on: aStream timing: aTiming [
	"An entity can hold a file open."

	[ super writeResponseSafely: aZnResponse on: aStream timing: aTiming ] ensure: [ aZnResponse clearEntity ]
]

{ #category : 'private' }
H2Server >> writeResponseTerminationExceptionSet [

	^ super writeResponseTerminationExceptionSet , H2StreamEnded
]

{ #category : 'requests' }
H2Server >> writerFor: aZnResponse [

	| code |
	code := aZnResponse code.
	code < 200 ifTrue: [ H2MalformedMessage signal: ('A handler cannot answer {1} in HTTP/2' format: { code }) ].
	(#( 204 205 304 ) includes: code) ifTrue: [ aZnResponse clearEntity ].
	^ H2MessageWriter response: aZnResponse
]
