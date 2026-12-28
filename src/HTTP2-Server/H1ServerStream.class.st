"
I am a request over HTTP/1.1 and its answer. A handler uses me as an H2ServerStream, and need not know what the client speaks.

	stream sendHeaders: { HPACKHeader name: ':status' value: '200' } endStream: false.
	stream write: 'Hello' asByteArray.
	stream finishSending

Trailers reach the client when they are known before the headers leave, see #trailersToSend:, or when the answer has no content-length.

- writer: the H1AnswerWriter of my answer.

"
Class {
	#name : 'H1ServerStream',
	#superclass : 'H2ServerStream',
	#instVars : [
		'writer'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'private' }
H1ServerStream >> canEndWith: trailerHeaders [
	"Clients of HTTP/1.1 need not look at trailers."

	^ false
]

{ #category : 'sending' }
H1ServerStream >> finishSendingWithTrailers: headers [

	H2Trailers from: headers.
	super finishSendingWithTrailers: headers
]

{ #category : 'testing' }
H1ServerStream >> hasTrailers [
	"Whether trailers come after the body, as far as it is known now."

	^ pendingTrailers isNotNil or: [ self hasTrailersToSend ]
]

{ #category : 'ending' }
H1ServerStream >> interruptWithHeaders: headers trailers: trailerHeaders [

	H2ResponseHeaders from: headers.
	super interruptWithHeaders: headers trailers: trailerHeaders
]

{ #category : 'testing' }
H1ServerStream >> isAheadOfRequest [
	"Whether the whole answer is here and the body of the request is not."

	^ isSendingDone and: [ isRemoteEnded not ]
]

{ #category : 'sending' }
H1ServerStream >> sendHeaders: headers endStream: aBoolean [
	"HTTP/2 can carry the end of a line in a header without harm. Here it would begin another header, or another answer. So each one is checked."

	H2ResponseHeaders from: headers.
	super sendHeaders: headers endStream: aBoolean
]

{ #category : 'frames' }
H1ServerStream >> writeData: aByteArray endStream: aBoolean [
	"HTTP/1.1 has no window. What the network takes is the only limit."

	sendWindow := sendWindow + aByteArray size.
	super writeData: aByteArray endStream: aBoolean
]

{ #category : 'accessing' }
H1ServerStream >> writer [

	^ writer ifNil: [
			  writer := (H1AnswerWriter on: connection buffer)
				            isHead: (request isNotNil and: [ request method = 'HEAD' ]);
				            isOld: connection isClientOld;
				            yourself ]
]
