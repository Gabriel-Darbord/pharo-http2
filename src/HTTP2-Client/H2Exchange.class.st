"
I am one request of an H2Client and its answer, which can still be on its way.

	exchange := client getAsync: '/items/1'.
	exchange value contents

#value waits for the whole answer, a ZnResponse. It signals the error when there is none: an H2StreamEnded, of which H2Timeout is a kind, or an H2TransportError. #response waits only until the headers have come. The entity is then a ZnStreamingEntity, and who reads it gets the body piece by piece. Use the one or the other.

	exchange response entity stream nextAvailable

#cancel tells the server that nobody needs the answer. #trailers has the headers that came after the body.

A server can end a connection while requests wait. Those that it surely did nothing with are sent again on a new connection. So are those that got no answer, when their method can be repeated without harm (RFC 9110, 9.2.2). This happens when somebody asks for #value or #response. A body that can be read only once is not sent again.

- stream: the H2ClientStream that I am on, nil when I have none yet;
- startError: why I could not start;
- sendError: why the body could not be written, an error of the one who made the entity;
- attempts: how often I was sent in vain.
"
Class {
	#name : 'H2Exchange',
	#superclass : 'Object',
	#instVars : [
		'client',
		'request',
		'stream',
		'trailersBlock',
		'response',
		'mutex',
		'startError',
		'sendError',
		'isCancelled',
		'startedAt',
		'timeLimit',
		'attempts',
		'starting',
		'writer',
		'zincCall'
	],
	#category : 'HTTP2-Client-Requests',
	#package : 'HTTP2-Client',
	#tag : 'Requests'
}

{ #category : 'instance creation' }
H2Exchange class >> client: anH2Client request: aZnRequest [

	^ self basicNew initializeClient: anH2Client request: aZnRequest
]

{ #category : 'accessing' }
H2Exchange class >> entityClassesInMemory [
	"These can be written more than once, and nobody waits for their bytes."

	^ {
		  ZnStringEntity.
		  ZnByteArrayEntity.
		  ZnApplicationFormUrlEncodedEntity }
]

{ #category : 'accessing' }
H2Exchange class >> maximumAttempts [
	"How often a request can be sent in vain."

	^ 5
]

{ #category : 'private' }
H2Exchange >> bodyReader [

	^ zincCall ifNil: [ H2EntityReader on: stream ]
]

{ #category : 'cancelling' }
H2Exchange >> cancel [
	"Nobody needs the answer. Who waits for it gets an H2StreamEnded."

	isCancelled := true.
	stream ifNotNil: [ stream cancel ].
	zincCall ifNotNil: [ zincCall cancel ]
]

{ #category : 'repeating' }
H2Exchange >> countAttemptOn: aStream [
	"A request that only waited behind others was not sent in vain. A server that refuses gets some time."

	(aStream isOpened not and: [ aStream connection answeredCount > 0 ]) ifTrue: [ ^ self ].
	attempts := attempts + 1.
	(Delay forMilliseconds: attempts * 20) wait
]

{ #category : 'http/1.1' }
H2Exchange >> fallBackToZinc [

	zincCall := H2ZincCall client: client request: request milliseconds: self remainingMilliseconds.
	isCancelled ifTrue: [ zincCall cancel ].
	zincCall start
]

{ #category : 'initialization' }
H2Exchange >> initializeClient: anH2Client request: aZnRequest [

	self initialize.
	client := anH2Client.
	request := aZnRequest.
	mutex := H2Lock new.
	starting := H2Lock new.
	isCancelled := false.
	attempts := 0
]

{ #category : 'testing' }
H2Exchange >> isBodyInMemory [

	^ request hasEntity not or: [ self class entityClassesInMemory anySatisfy: [ :each | request entity isKindOf: each ] ]
]

{ #category : 'testing' }
H2Exchange >> isBodySmall [

	^ self isBodyInMemory and: [
		  request hasEntity not or: [ (request entity contentLength ifNil: [ ^ false ]) <= client limits sendBufferSize ] ]
]

{ #category : 'testing' }
H2Exchange >> isCancelled [

	^ isCancelled
]

{ #category : 'testing' }
H2Exchange >> isIdempotent [
	"Whether asking twice has the effect of asking once (RFC 9110, 9.2.2)."

	^ #( 'GET' 'HEAD' 'PUT' 'DELETE' 'OPTIONS' 'TRACE' ) includes: request method asString
]

{ #category : 'http/1.1' }
H2Exchange >> mayFallBackAfter: anError [
	"A body that can be read only once may be half gone."

	^ client fallsBackToZinc and: [ anError needsHTTP11 and: [ self isBodyInMemory or: [ stream isNil ] ] ]
]

{ #category : 'repeating' }
H2Exchange >> mayRepeat: aStream [
	"Only what the server surely did nothing with, or what does no harm when it is done twice. Not when the server never spoke HTTP/2."

	| failure |
	failure := aStream failure.
	(isCancelled or: [ self isBodyInMemory not or: [ attempts >= self class maximumAttempts ] ]) ifTrue: [ ^ false ].
	(failure mayBeRepeated and: [ aStream connection isEstablished ]) ifFalse: [ ^ false ].
	^ failure isUnprocessed or: [ self isIdempotent and: [ aStream hasAnswer not and: [ aStream connection isEnding ] ] ]
]

{ #category : 'starting' }
H2Exchange >> openStream [

	startError := sendError := nil.
	stream := [ client newStream ]
		          on: H2Error
		          do: [ :error |
				          ^ (self mayFallBackAfter: error)
					            ifTrue: [
							            client beWithoutHTTP2.
							            self fallBackToZinc ]
					            ifFalse: [ startError := error ] ].
	stream
		exchange: self;
		trailersToSend: trailersBlock;
		timeout: (client timeout ifNotNil: [ :seconds | (seconds * 1000) rounded ]);
		timeLimit: self remainingMilliseconds.
	request method = #HEAD ifTrue: [ stream beBodyless ].
	isCancelled ifTrue: [ stream cancel ].
	self send
]

{ #category : 'printing' }
H2Exchange >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: request method;
		space.
	request uri printPathQueryFragmentOn: aStream.
	stream ifNotNil: [
			aStream
				nextPutAll: ', ';
				nextPutAll: stream stateName ].
	aStream nextPut: $)
]

{ #category : 'private' }
H2Exchange >> recoverFrom: anError on: aStream [
	"A server that never spoke HTTP/2 never will."

	sendError ifNotNil: [ H2Error signal: 'The body could not be written. ' , sendError description ].
	(self mayFallBackAfter: anError) ifTrue: [
			aStream connection isEstablished ifFalse: [ client beWithoutHTTP2 ].
			^ self fallBackToZinc ].
	(self mayRepeat: aStream) ifTrue: [ ^ self repeatAllOn: aStream ].
	aStream connection signalNotSupportedAfter: anError.
	anError pass
]

{ #category : 'private' }
H2Exchange >> remainingMilliseconds [
	"0 when the time is over."

	timeLimit ifNil: [ ^ nil ].
	^ (timeLimit * 1000) rounded - (Time millisecondsSince: startedAt) max: 0
]

{ #category : 'repeating' }
H2Exchange >> repeat: aStream [
	"Another process can have done it already."

	starting critical: [
			(stream == aStream and: [ self mayRepeat: aStream ]) ifTrue: [
					self countAttemptOn: aStream.
					self openStream ] ]
]

{ #category : 'repeating' }
H2Exchange >> repeatAllOn: aStream [
	"The others that the server refused with me go to the new connection too, for else each of them would wait until somebody asks for its answer."

	aStream connection takeRefusedStreams do: [ :each | each exchange ifNotNil: [ :exchange | exchange repeat: each ] ].
	self repeat: aStream
]

{ #category : 'accessing' }
H2Exchange >> request [

	^ request
]

{ #category : 'answer' }
H2Exchange >> response [
	"The answer as soon as its headers have come. Its entity is a ZnStreamingEntity, and reading that waits for the body."

	^ self responseReadBy: [ :reader :znResponse | reader streamInto: znResponse ]
]

{ #category : 'private' }
H2Exchange >> responseReadBy: aBlock [
	"A body that was read in part cannot be read again."

	^ mutex critical: [
			  response ifNil: [
					  | answer znResponse |
					  answer := self waitForAnswer.
					  [
						  znResponse := answer asZnResponse.
						  aBlock value: self bodyReader value: znResponse ] ifCurtailed: [ self cancel ].
					  response := znResponse ] ]
]

{ #category : 'starting' }
H2Exchange >> send [
	"A small body fits in the queue of the stream, so writing it does not wait."

	| current |
	current := stream.
	self isBodySmall ifTrue: [ ^ self sendOn: current ].
	[ self sendOn: current ] newProcess
		priority: Processor activePriority;
		name: 'HTTP/2 body';
		resume
]

{ #category : 'starting' }
H2Exchange >> sendOn: aStream [
	"When the stream ends before the body does, the one who reads the answer learns it."

	[
		[ writer writeOn: aStream ]
			on: H2StreamEnded
			do: [ ] ]
		on: Error
		do: [ :error |
				sendError := error.
				aStream cancel ]
]

{ #category : 'starting' }
H2Exchange >> start [
	"Signals H2MalformedMessage when the headers of the request break a rule. All other errors wait until somebody asks for the answer."

	writer := H2MessageWriter request: request scheme: client url scheme asString.
	writer headers.
	startedAt := Time millisecondClockValue.
	client isWithoutHTTP2 ifTrue: [ ^ self fallBackToZinc ].
	starting critical: [ self openStream ]
]

{ #category : 'accessing' }
H2Exchange >> stream [
	"The H2ClientStream that carries me now, or nil."

	^ stream
]

{ #category : 'accessing' }
H2Exchange >> timeLimit: seconds [
	"For all of me. nil for no limit. Send it before #start."

	timeLimit := seconds
]

{ #category : 'answer' }
H2Exchange >> trailers [
	"The headers that came after the body, as ZnHeaders. Waits for the end of the body, so read it first."

	^ (zincCall isNotNil or: [ stream isNil or: [ stream atEnd not or: [ stream trailers isNil ] ] ])
		  ifTrue: [ ZnHeaders new ]
		  ifFalse: [ stream trailers asZnHeaders ]
]

{ #category : 'accessing' }
H2Exchange >> trailers: aBlock [
	"The block answers associations, the headers to send after the body. It runs once the body is written. Send it before #start."

	trailersBlock := aBlock
]

{ #category : 'evaluating' }
H2Exchange >> value [
	"The whole answer, a ZnResponse. Waits for it."

	^ self responseReadBy: [ :reader :znResponse | reader readInto: znResponse ]
]

{ #category : 'private' }
H2Exchange >> waitForAnswer [
	"The H2ResponseHeaders, or the H2ZincCall. Both answer a ZnResponse. Sends the request again when it may."

	[
		| current |
		zincCall ifNotNil: [ ^ zincCall ].
		startError ifNotNil: [ startError signalAgain ].
		current := stream.
		[ ^ current answer ]
			on: H2StreamEnded
			do: [ :error | self recoverFrom: error on: current ] ] repeat
]
