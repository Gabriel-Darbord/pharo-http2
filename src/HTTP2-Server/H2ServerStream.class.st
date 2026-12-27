"
I am a stream seen by the server: I get a request, and send its answer.

	stream request path.
	stream sendHeaders: { HPACKHeader name: ':status' value: '200' } endStream: false.
	stream write: 'Hello' asByteArray.
	stream finishSending

When the answer is complete and the client still sends its body, nobody needs the rest. I then end with NO_ERROR (RFC 9113, 8.1).

A handler can ask to hear that its work is for nobody any more, and end then:

	handler := Processor activeProcess.
	stream whenAbandoned: [ handler terminate ]

- request: the H2RequestHeaders, or nil when they were too large to keep;
- isContinueExpected: the client waits for a 100 before it sends the body (RFC 9110, 10.1.1). It gets one when somebody reads;
- answerHeaders: the headers of the answer, or nil before somebody has sent them. They can still wait to leave;
- interruption: another process has ended the answer, an H2StreamEnded, or nil;
- abandonedBlock: what runs when nobody takes the answer any more, or nil;
- isHandlerOver: the handler has done its work, so nobody has to stop it;
- room: the H2Room of the body in the memory of the server;
- unpackedSize: how many bytes a compressed body has become, beside those that came.
"
Class {
	#name : 'H2ServerStream',
	#superclass : 'H2Stream',
	#instVars : [
		'request',
		'isContinueExpected',
		'room',
		'unpackedSize',
		'interruption',
		'abandonedBlock',
		'isHandlerOver',
		'answerHeaders'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'receiving' }
H2ServerStream >> atEnd [

	self sendContinue.
	^ super atEnd
]

{ #category : 'private' }
H2ServerStream >> canEndWith: trailerHeaders [
	"Whether the client sees that the answer was cut. Without trailers, or after a part of what the content-length says, it could take the answer for a whole one or a wrong one."

	^ trailerHeaders isNotEmpty and: [
		  (isPartWritten or: [ sendQueue isNotEmpty ]) not and: [ answerHeaders noneSatisfy: [ :each | each name = 'content-length' ] ] ]
]

{ #category : 'accessing' }
H2ServerStream >> clientCertificate [
	"What the client has shown, an H2TLSCertificate, or nil."

	^ connection clientCertificate
]

{ #category : 'room for the body' }
H2ServerStream >> countUnpacked: count [
	"The compressed body has become so many bytes more."

	unpackedSize := unpackedSize + count.
	self growRoom
]

{ #category : 'frames' }
H2ServerStream >> endLocal [

	super endLocal.
	isRemoteEnded ifFalse: [
		connection reset: self because: (H2StreamEnded code: H2ErrorCode noError text: 'The answer is already complete') ]
]

{ #category : 'sending' }
H2ServerStream >> endUnfinished [
	"My handler is over. Without a whole answer, the client learns at once that no more comes."

	self handlerIsOver.
	isSendingDone ifTrue: [ ^ self ].
	self resetWith: (H2StreamEnded code: H2ErrorCode internalError text: 'The handler has not finished its answer')
]

{ #category : 'frames' }
H2ServerStream >> failWith: aFailure [
	"An answer that is complete is not abandoned, even when the client was still sending."

	failure ifNotNil: [ ^ self ].
	super failWith: aFailure.
	isLocalEnded ifFalse: [ self tellAbandoned: aFailure ]
]

{ #category : 'room for the body' }
H2ServerStream >> growRoom [

	room ifNotNil: [ room bodyHasSize: self readSize + unpackedSize ]
]

{ #category : 'ending' }
H2ServerStream >> handlerIsOver [
	"Send me before anything that can wait for the lock, for the block must not run from now on."

	isHandlerOver := true.
	abandonedBlock := nil
]

{ #category : 'testing' }
H2ServerStream >> hasAnswerLeft [
	"Whether the client gets the headers of the answer, whatever happens now. All that wait leave together."

	^ self isAnswered and: [ pendingHeaders isEmpty ]
]

{ #category : 'testing' }
H2ServerStream >> hasRequest [
	"Headers that were too large are not kept. Then I am answered already."

	^ request isNotNil or: [ self isAnswered ]
]

{ #category : 'initialization' }
H2ServerStream >> initialize [

	super initialize.
	isContinueExpected := isHandlerOver := false.
	unpackedSize := 0
]

{ #category : 'ending' }
H2ServerStream >> interruptWithHeaders: headers trailers: trailerHeaders [
	"For another process than that of my handler, when the time for the answer is over, for example. The answer ends now. When none of it has left, it is these headers alone. When it has begun, these trailers end it. Both are collections of HPACKHeaders.

	The client must not take half an answer for a whole one. So I end with RST_STREAM when there are no trailers, when a part of the body still waits, and when the answer has a content-length.

	What my handler still sends then signals H2StreamEnded. An answer that was already complete leaves as it is."

	connection lock critical: [
			isSendingDone ifTrue: [ ^ self stopGathering ].
			self isClosed ifTrue: [ ^ self ].
			interruption := H2StreamEnded code: H2ErrorCode cancel text: 'The answer was interrupted'.
			self hasAnswerLeft
				ifFalse: [ self replaceAnswerBy: headers ]
				ifTrue: [
						(self canEndWith: trailerHeaders) ifFalse: [ ^ connection reset: self because: interruption ].
						pendingTrailers := trailerHeaders.
						isSendingDone := true ].
			self stopGathering.
			connection streamCanWrite: self.
			self tellAbandoned: interruption ]
]

{ #category : 'testing' }
H2ServerStream >> isAnswered [
	"Whether the headers of the answer are on their way."

	^ answerHeaders isNotNil
]

{ #category : 'testing' }
H2ServerStream >> isHandlerOver [

	^ isHandlerOver
]

{ #category : 'testing' }
H2ServerStream >> isWaitingForMore [
	"A whole body has to be complete. What is here and not read yet, such as the byte that came just now, changes nothing."

	^ self keepsBody or: [ super isWaitingForMore ]
]

{ #category : 'testing' }
H2ServerStream >> keepsBody [
	"The server reads the whole body before the handler runs."

	^ room isNotNil and: [ room keepsBody ]
]

{ #category : 'frames' }
H2ServerStream >> openAs: anInteger [

	super openAs: anInteger.
	isOpened := true
]

{ #category : 'private' }
H2ServerStream >> queueHeaders: headers endStream: aBoolean [

	isContinueExpected := false.
	answerHeaders := headers.
	super queueHeaders: headers endStream: aBoolean
]

{ #category : 'receiving' }
H2ServerStream >> readInto: aByteArray startingAt: anInteger count: count [

	| read |
	self sendContinue.
	read := super readInto: aByteArray startingAt: anInteger count: count.
	self growRoom.
	^ read
]

{ #category : 'frames' }
H2ServerStream >> receiveData: aFrame [
	"A handler that does not read lets the bytes wait. It runs already, so the request must not look as if it could be sent again."

	super receiveData: aFrame.
	room ifNil: [ ^ self ].
	[ room unreadBytesAre: self unreadSize ]
		on: H2NoRoom , ZnEntityTooLarge
		do: [ :error | H2StreamError signalCode: H2ErrorCode enhanceYourCalm text: 'The requests hold too many bytes' streamId: id ]
]

{ #category : 'frames' }
H2ServerStream >> receiveHeaders: headers endStream: aBoolean [

	self hasRequest ifTrue: [ ^ self receiveTrailers: headers endStream: aBoolean ].
	request := H2RequestHeaders from: headers.
	expectedSize := request contentLength.
	aBoolean
		ifTrue: [ self endRemote ]
		ifFalse: [ isContinueExpected := (request at: 'expect' ifAbsent: [ '' ]) asLowercase = '100-continue' ].
	connection startHandlerOf: self
]

{ #category : 'frames' }
H2ServerStream >> receiveLargeHeadersEndStream: aBoolean [
	"RFC 9113, 10.5.1. The server can have an answer for this, which needs no handler. It costs the client as much of its allowance as an end without an answer. Trailers have no such answer."

	self hasRequest ifTrue: [ ^ super receiveLargeHeadersEndStream: aBoolean ].
	connection largeHeadersAnswer ifNil: [ super receiveLargeHeadersEndStream: aBoolean ] ifNotNil: [ :headers |
			connection countNuisance.
			aBoolean ifTrue: [ self endRemote ].
			self sendHeaders: headers endStream: true ]
]

{ #category : 'room for the body' }
H2ServerStream >> releaseRoom [
	"My handler is over."

	room ifNotNil: [ room giveBack ]
]

{ #category : 'private' }
H2ServerStream >> replaceAnswerBy: headers [
	"Nothing of the answer has left. Who waits for room in my queue learns that there is nothing to wait for."

	pendingHeaders removeAll.
	sendQueue removeAll.
	self queueHeaders: headers endStream: true.
	changed signalAll
]

{ #category : 'accessing' }
H2ServerStream >> request [

	^ request
]

{ #category : 'room for the body' }
H2ServerStream >> room: anH2Room [
	"A whole body has to come fast enough, for it stays in memory until it is complete."

	room := anH2Room.
	room keepsBody ifTrue: [ received least: connection limits stallBytes ]
]

{ #category : 'sending' }
H2ServerStream >> sendContinue [
	"The client can also have sent the body without waiting. An interim answer is no answer yet, so I am not answered."

	isContinueExpected ifFalse: [ ^ self ].
	isContinueExpected := false.
	receivedSize = 0 ifTrue: [ self when: [ true ] send: [ pendingHeaders addLast: { (HPACKHeader name: ':status' value: '100') } ] ]
]

{ #category : 'private' }
H2ServerStream >> signalNotSent [

	interruption ifNotNil: [ interruption signalAgain ].
	super signalNotSent
]

{ #category : 'private' }
H2ServerStream >> startReading [
	"The server reads a whole body all the time, piece by piece. So the time does not begin again with each piece."

	self keepsBody ifFalse: [ super startReading ]
]

{ #category : 'private' }
H2ServerStream >> tellAbandoned: aFailure [
	"The lock is held."

	abandonedBlock ifNotNil: [ :block |
			abandonedBlock := nil.
			connection tell: block thatIsAbandoned: self because: aFailure ]
]

{ #category : 'ending' }
H2ServerStream >> whenAbandoned: aBlock [
	"The block runs when nobody takes the answer of my handler any more: the client has cancelled, its connection has ended, a time limit is over, or another process has sent #interruptWithHeaders:trailers:. It gets the reason, an H2StreamEnded. It runs once, in a process of its own, and never after my handler is over. So it can terminate the process of the handler."

	connection lock critical: [
			abandonedBlock := aBlock.
			(interruption ifNil: [ isLocalEnded ifFalse: [ failure ] ]) ifNotNil: [ :reason | self tellAbandoned: reason ] ]
]
