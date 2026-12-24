"
I am a stream seen by the server: I get a request, and send its answer.

	stream request path.
	stream sendHeaders: { HPACKHeader name: ':status' value: '200' } endStream: false.
	stream write: 'Hello' asByteArray.
	stream finishSending

When the answer is complete and the client still sends its body, nobody needs the rest. I then end with NO_ERROR (RFC 9113, 8.1).

- request: the H2RequestHeaders;
- isContinueExpected: the client waits for a 100 before it sends the body (RFC 9110, 10.1.1). It gets one when somebody reads.
"
Class {
	#name : 'H2ServerStream',
	#superclass : 'H2Stream',
	#instVars : [
		'request',
		'isContinueExpected'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'receiving' }
H2ServerStream >> atEnd [

	self sendContinue.
	^ super atEnd
]

{ #category : 'frames' }
H2ServerStream >> endLocal [

	super endLocal.
	isRemoteEnded ifFalse: [
		connection reset: self because: (H2StreamEnded code: H2ErrorCode noError text: 'The answer is already complete') ]
]

{ #category : 'initialization' }
H2ServerStream >> initialize [

	super initialize.
	isContinueExpected := false
]

{ #category : 'frames' }
H2ServerStream >> openAs: anInteger [

	super openAs: anInteger.
	isOpened := true
]

{ #category : 'receiving' }
H2ServerStream >> readInto: aByteArray startingAt: anInteger count: count [

	self sendContinue.
	^ super readInto: aByteArray startingAt: anInteger count: count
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

{ #category : 'accessing' }
H2ServerStream >> request [

	^ request
]

{ #category : 'sending' }
H2ServerStream >> sendContinue [
	"The client can also have sent the body without waiting."

	isContinueExpected ifFalse: [ ^ self ].
	isContinueExpected := false.
	receivedSize = 0 ifTrue: [ self sendHeaders: { (HPACKHeader name: ':status' value: '100') } endStream: false ]
]

{ #category : 'sending' }
H2ServerStream >> sendHeaders: headers endStream: aBoolean [

	isContinueExpected := false.
	super sendHeaders: headers endStream: aBoolean
]
