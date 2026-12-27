"
I am a stream seen by the server: I get a request, and send its answer.

	stream request path.
	stream sendHeaders: { HPACKHeader name: ':status' value: '200' } endStream: false.
	stream write: 'Hello' asByteArray.
	stream finishSending

When the answer is complete and the client still sends its body, nobody needs the rest. I then end with NO_ERROR (RFC 9113, 8.1).

- request: the H2RequestHeaders;
- isContinueExpected: the client waits for a 100 before it sends the body (RFC 9110, 10.1.1). It gets one when somebody reads;
- room: the H2Room of the body in the memory of the server;
- unpackedSize: how many bytes a compressed body has become, beside those that came.
"
Class {
	#name : 'H2ServerStream',
	#superclass : 'H2Stream',
	#instVars : [
		'request',
		'isContinueExpected',
		'isAnswered',
		'room',
		'unpackedSize'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'receiving' }
H2ServerStream >> atEnd [

	self sendContinue.
	^ super atEnd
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

	isSendingDone ifTrue: [ ^ self ].
	self resetWith: (H2StreamEnded code: H2ErrorCode internalError text: 'The handler has not finished its answer')
]

{ #category : 'room for the body' }
H2ServerStream >> growRoom [

	room ifNotNil: [ room bodyHasSize: self readSize + unpackedSize ]
]

{ #category : 'initialization' }
H2ServerStream >> initialize [

	super initialize.
	isContinueExpected := isAnswered := false.
	unpackedSize := 0
]

{ #category : 'testing' }
H2ServerStream >> isAnswered [
	"Whether the headers of the answer are on their way."

	^ isAnswered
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

	request ifNotNil: [ ^ self receiveTrailers: headers endStream: aBoolean ].
	request := H2RequestHeaders from: headers.
	expectedSize := request contentLength.
	aBoolean
		ifTrue: [ self endRemote ]
		ifFalse: [ isContinueExpected := (request at: 'expect' ifAbsent: [ '' ]) asLowercase = '100-continue' ].
	connection startHandlerOf: self
]

{ #category : 'room for the body' }
H2ServerStream >> releaseRoom [
	"My handler is over."

	room ifNotNil: [ room giveBack ]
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
	"The client can also have sent the body without waiting."

	isContinueExpected ifFalse: [ ^ self ].
	isContinueExpected := false.
	receivedSize = 0 ifTrue: [ super sendHeaders: { (HPACKHeader name: ':status' value: '100') } endStream: false ]
]

{ #category : 'sending' }
H2ServerStream >> sendHeaders: headers endStream: aBoolean [

	isContinueExpected := false.
	isAnswered := true.
	super sendHeaders: headers endStream: aBoolean
]

{ #category : 'private' }
H2ServerStream >> startReading [
	"The server reads a whole body all the time, piece by piece. So the time does not begin again with each piece."

	self keepsBody ifFalse: [ super startReading ]
]
