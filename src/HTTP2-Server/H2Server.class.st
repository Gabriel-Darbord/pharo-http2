"
I am a server for HTTP/2, and for HTTP/1.1 on the same port. I am a Zinc server too: the delegates, the authenticators, the sessions, the options and the log events of Zinc work with me, and so does a handler that was written for ZnServer. Only the connections are others.

	server := H2Server on: 8080.
	server onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'Hello ', request uri lastPathSegment asString) ].
	server start.
	(H2Client to: 'http://localhost:8080') get: '/you'.
	server stop

Without a certificate, a client that begins with HTTP/2 gets HTTP/2 (h2c), and every other client gets HTTP/1.1, as a browser does. A browser speaks HTTP/2 only over TLS, where the handshake says what both sides speak:

	H2Server on: 8443 certificate: 'server.pem' key: 'server.key'

Both files are PEM. The first one has the certificate of the server, then those between it and its authority. When the files change, new connections get the new certificate within a few seconds. A client that asks for neither HTTP/2 nor HTTP/1.1 is refused, and one that does not say what it speaks gets HTTP/1.1. The clients can have to show a certificate too, see H2ServerTLSSettings, and a handler reads it with H2CurrentStream value clientCertificate.

Each request runs in a process of its own, so a slow one does not hold the others. With HTTP/2 it does not even hold those of the same connection.

A handler gets the whole body, as with ZnServer. With streamsBodies: true it runs as soon as the headers are here, and the entity is a ZnStreamingEntity. For an answer that is written piece by piece, use an H2WritingEntity. For trailers, see H2CurrentStream.

Another protocol on top of HTTP needs no Zinc. With #onStream: a block gets the H2ServerStream of each request, and does all with it:

	server onStream: [ :stream |
		stream sendHeaders: { HPACKHeader name: ':status' value: '204' } endStream: true ]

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
		'tlsSettings',
		'certificates',
		'certificateWatch',
		'certificateErrorHandler',
		'handshakeErrorHandler',
		'streamHandler',
		'largeHeadersAnswer'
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
H2Server >> answerStream: aStream [

	streamHandler ifNotNil: [ ^ streamHandler value: aStream ].
	self withDynamicVariablesDo: [ self executeOneRequestResponseOn: aStream ]
]

{ #category : 'private - TLS' }
H2Server >> certificates [
	"An H2ServerCertificates, or nil without TLS. Signals H2TLSError when the first certificate cannot be used."

	tlsSettings ifNil: [ ^ nil ].
	^ certificates ifNil: [ certificates := H2ServerCertificates settings: tlsSettings ]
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
H2Server >> connection: aConnection becomes: anotherConnection [
	"The client speaks HTTP/1.1, so another kind of connection goes on with it."

	connectionsLock critical: [
			connections
				remove: aConnection ifAbsent: [ ];
				add: anotherConnection ]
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

{ #category : 'private - TLS' }
H2Server >> endCertificateWatch [

	certificateWatch ifNotNil: [ :watch | watch terminate ].
	certificateWatch := nil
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
		[ H2CurrentStream value: aStream during: [ self answerStream: aStream ] ]
			on: Error
			do: [ :error |
					self debugMode ifTrue: [ error pass ].
					self logServerHandlerError: error ] ] ensure: [ aStream endUnfinished ]
]

{ #category : 'connections' }
H2Server >> handlerPriority [

	^ Processor userInterruptPriority
]

{ #category : 'private - TLS' }
H2Server >> handshakeOf: aConnection failedBecause: anError [
	"My connection sends this from its own process."

	self tell: handshakeErrorHandler about: anError of: aConnection
]

{ #category : 'room for bodies' }
H2Server >> heldBodyBytes [
	"How many bytes the bodies of the running requests hold now."

	^ budget used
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

{ #category : 'testing' }
H2Server >> keepsBodies [
	"Whether a handler starts only when the whole body is here."

	^ (streamsBodies or: [ streamHandler isNotNil ]) not
]

{ #category : 'options' }
H2Server >> largeHeadersAnswer [
	"The HPACKHeaders that answer a request whose headers are larger than my limits allow, or nil."

	^ largeHeadersAnswer
]

{ #category : 'options' }
H2Server >> largeHeadersAnswer: headers [
	"The HPACKHeaders that answer a request whose headers are larger than my limits allow. They are the whole answer, and no handler runs. With nil, as at first, such a stream is reset."

	largeHeadersAnswer := headers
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

{ #category : 'private - TLS' }
H2Server >> lookAtCertificates [
	"The block of the user runs when the certificates are free again, for it can take long."

	| failure |
	[ self certificates ifNotNil: [ :all | all look ] ]
		on: Error
		do: [ :error | failure := error freeze ].
	failure ifNil: [ ^ self ].
	self logServerReadError: failure.
	self tell: certificateErrorHandler about: failure of: self
]

{ #category : 'room for bodies' }
H2Server >> makeRoomFor: aStream [
	"For the body of a request that begins. Answers false when too many requests hold bytes already. A whole body that never fits gets an answer that says so, see #readBodyOf:from:."

	| room size |
	aStream isWithoutBody ifTrue: [ ^ true ].
	room := H2Room ofConnection: aStream connection budget ofServer: budget limits: limits.
	room keepsBody: self keepsBodies.
	aStream room: room.
	size := aStream request contentLength.
	room keepsBody
		ifTrue: [ (size isNil or: [ size > limits maximumConnectionBodyBytes ]) ifTrue: [ size := 0 ] ]
		ifFalse: [ size := (size ifNil: [ limits streamWindow ]) min: (limits streamWindow min: limits maximumConnectionBodyBytes) ].
	^ room promise: size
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

{ #category : 'options' }
H2Server >> onCertificateError: aBlock [
	"The block gets the H2TLSError when a certificate that has changed while I run cannot be used. New connections then still get the one before. The log of Zinc has the error too."

	certificateErrorHandler := aBlock
]

{ #category : 'options' }
H2Server >> onHandshakeError: aBlock [
	"The block gets the error that ended a TLS handshake, and the H2ServerConnection, whose transport knows the remoteAddress. Without it nobody is told, for anybody can cause such errors, and as many as they like."

	handshakeErrorHandler := aBlock
]

{ #category : 'accessing' }
H2Server >> onRequest: aBlock [
	"The block gets a ZnRequest and answers a ZnResponse. The same as #onRequestRespond:."

	self onRequestRespond: aBlock
]

{ #category : 'options' }
H2Server >> onStream: aBlock [
	"For a protocol of its own on top of HTTP/2. The block gets the H2ServerStream of each request as soon as its headers are here, in a process of its own, and does all with it: no delegate, no authenticator and no ZnRequest take part. When the block ends without a whole answer, the stream is reset. nil goes back to requests of Zinc."

	streamHandler := aBlock
]

{ #category : 'requests' }
H2Server >> readBodyOf: aZnRequest from: aStream [

	(aStream request contentLength ifNil: [ 0 ]) > limits maximumConnectionBodyBytes ifTrue: [ ZnEntityTooLarge signal ].
	(H2RequestEntityReader on: aStream)
		maximumSize: (self localOptions at: #maximumEntitySize);
		readInto: aZnRequest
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

{ #category : 'options' }
H2Server >> reloadCertificate [
	"Takes the files of now for the next connections. Without me, I notice a change within a few seconds. Send me to know at once whether it can be used: if not, I signal an H2TLSError and keep the certificate that I have."

	(tlsSettings isNotNil and: [ self isRunning ]) ifFalse: [ self error: 'The server does not run with TLS' ].
	self certificates reload
]

{ #category : 'requests' }
H2Server >> requestFrom: aStream [

	| request |
	request := aStream request asZnRequest.
	aStream connection transport peerAddress ifNotNil: [ :address | request headers at: ZnConstants remoteAddressHeader put: address ].
	streamsBodies
		ifTrue: [ (H2EntityReader on: aStream) streamInto: request ]
		ifFalse: [ self readBodyOf: request from: aStream ].
	^ request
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
		log: log;
		acceptHTTP11.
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

	certificates := tlsSettings ifNotNil: [ :settings | H2ServerCertificates settings: settings ].
	self makeRoomForSockets.
	super start.
	self watchCertificates
]

{ #category : 'public' }
H2Server >> stop: aBoolean [
	"Takes no new connection and no new request, and lets the running ones finish within the time of my limits. Then the rest ends."

	self isRunning ifFalse: [ ^ self ].
	self endCertificateWatch.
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

{ #category : 'private - TLS' }
H2Server >> tell: aBlockOrNil about: anError of: anObject [
	"An error in the block of the user must not end the process that tells it."

	aBlockOrNil ifNil: [ ^ self ].
	[ aBlockOrNil cull: anError cull: anObject ]
		on: Error
		do: [ :error | self logServerHandlerError: error ]
]

{ #category : 'options' }
H2Server >> tlsSettings [
	"An H2ServerTLSSettings, or nil for a server without TLS."

	^ tlsSettings
]

{ #category : 'options' }
H2Server >> tlsSettings: anH2ServerTLSSettings [
	"Counts for new connections. nil turns TLS off."

	anH2ServerTLSSettings ifNotNil: [ :settings | settings acceptHTTP11 ].
	tlsSettings := anH2ServerTLSSettings.
	certificates := nil.
	self isRunning ifTrue: [ self watchCertificates ]
]

{ #category : 'connections' }
H2Server >> transportOn: aSocket [

	| transport |
	transport := H2SocketTransport on: aSocket.
	^ self certificates ifNil: [ transport ] ifNotNil: [ :all | H2TLSTransport on: transport session: all context newSession ]
]

{ #category : 'private - TLS' }
H2Server >> watchCertificates [
	"In a process of its own, for a file can be slow."

	tlsSettings ifNil: [ ^ self endCertificateWatch ].
	certificateWatch ifNotNil: [ ^ self ].
	certificateWatch := [
		                    [
			                    (Delay forSeconds: 1) wait.
			                    self lookAtCertificates ] repeat ] forkAt: Processor lowIOPriority named: 'HTTP/2 server certificate'
]

{ #category : 'request handling' }
H2Server >> write: aZnResponse on: aStream [
	"An answer to HEAD never has a body, an error does not either. It keeps the length."

	| response |
	response := aZnResponse.
	aStream request method = 'HEAD' ifTrue: [
			response := aZnResponse copy
				            clearEntity;
				            yourself ].
	(self writerFor: response) writeOn: aStream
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
	"An entity can hold a file open. The answer itself stays as it is, for the handler can give it again."

	| entity |
	entity := aZnResponse entity.
	[ super writeResponseSafely: aZnResponse on: aStream timing: aTiming ] ensure: [ entity ifNotNil: [ entity close ] ]
]

{ #category : 'private' }
H2Server >> writeResponseTerminationExceptionSet [

	^ super writeResponseTerminationExceptionSet , H2StreamEnded
]

{ #category : 'requests' }
H2Server >> writerFor: aZnResponse [
	"The handler can keep its answer, so what has no body is a copy."

	| code response |
	code := aZnResponse code.
	code < 200 ifTrue: [ H2MalformedMessage signal: ('A handler cannot answer {1}' format: { code }) ].
	response := aZnResponse.
	(#( 204 205 304 ) includes: code) ifTrue: [
			response := aZnResponse copy
				            resetEntity: nil;
				            yourself ].
	^ H2MessageWriter response: response
]
