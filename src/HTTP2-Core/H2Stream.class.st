"
I am one stream of a connection: a request and its answer (RFC 9113, 5). Bytes go both ways through me at the same time. My subclasses are the two sides, H2ClientStream and H2ServerStream.

What this side sends waits in my queue until the process that writes for the connection takes it. The queue has a limit, and so has the window that the other side gives me. Who sends more waits. In the other direction I keep no more bytes than the window that I give, and I open it again only when somebody has read them.

All that changes in me changes while the lock of the connection is held, and nothing waits while it holds it. The messages in the protocols sending, receiving and ending are for users, who do not hold it. Those in the protocol frames are for the connection, which does.

- id: my number, nil until the connection has room for me;
- isOpened: the other side knows me, for my first frame has come or gone;
- isSendingDone: this side has said all, but some of it can still wait in my queue;
- isLocalEnded and isRemoteEnded: the last frame of a side has gone, or has come;
- failure: why I ended before my messages were complete, an H2StreamEnded;
- sent and received: since when the other side takes too little of what I send, or sends too little;
- timeout: how many milliseconds that can last while I wait for it;
- timeLimit: how many milliseconds all of me can take, or nil.
"
Class {
	#name : 'H2Stream',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'id',
		'sendWindow',
		'sendQueue',
		'pendingHeaders',
		'pendingTrailers',
		'isSendingDone',
		'isLocalEnded',
		'isQueued',
		'receiveWindow',
		'unreturnedCredit',
		'receiveQueue',
		'trailers',
		'isRemoteEnded',
		'expectedSize',
		'receivedSize',
		'failure',
		'changed',
		'timeout',
		'isOpened',
		'isReading',
		'startedAt',
		'timeLimit',
		'trailersBlock',
		'sent',
		'received',
		'isGathering',
		'isPartWritten'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'instance creation' }
H2Stream class >> on: aConnection [

	^ self basicNew initializeConnection: aConnection
]

{ #category : 'receiving' }
H2Stream >> atEnd [
	"Whether the body has no more bytes. Waits until that is known."

	^ self whenReceived: [ receiveQueue isNotEmpty or: [ isRemoteEnded ] ] do: [ receiveQueue isEmpty ]
]

{ #category : 'frames' }
H2Stream >> canWrite [
	"Whether I have something to write that my own window allows."

	(id isNil or: [ isGathering or: [ self isClosed ] ]) ifTrue: [ ^ false ].
	pendingHeaders ifNotEmpty: [ ^ true ].
	sendQueue isNotEmpty ifTrue: [ ^ sendWindow > 0 ].
	^ isSendingDone and: [ isLocalEnded not ]
]

{ #category : 'ending' }
H2Stream >> cancel [
	"This side is not interested any more. Who still reads or writes gets an H2StreamEnded."

	self resetWith: (H2StreamEnded code: H2ErrorCode cancel text: 'The stream was cancelled')
]

{ #category : 'frames' }
H2Stream >> checkDataAllowed [
	"A body can only come after its headers."

	
]

{ #category : 'frames' }
H2Stream >> checkTimes [

	| since |
	(timeLimit isNotNil and: [ (Time millisecondsSince: startedAt) > timeLimit ]) ifTrue: [
		^ self endForTime: 'The time limit is over' ].
	timeout ifNil: [ ^ self ].
	since := self waitingSince ifNil: [ ^ self ].
	(Time millisecondsSince: since) > timeout ifTrue: [
		self endForTime: ('The other side has done nothing, or too little, for {1} ms' format: { timeout }) ]
]

{ #category : 'accessing' }
H2Stream >> connection [

	^ connection
]

{ #category : 'private' }
H2Stream >> countReceived: anInteger [
	"Something came for me, so many bytes of a body or a part of the headers."

	received add: anInteger
]

{ #category : 'frames' }
H2Stream >> endForTime: aString [

	connection reset: self because: (H2Timeout code: H2ErrorCode cancel text: aString)
]

{ #category : 'frames' }
H2Stream >> endLocal [

	isLocalEnded := true.
	isRemoteEnded ifTrue: [ connection streamIsOver: self ignoring: false ]
]

{ #category : 'frames' }
H2Stream >> endRemote [

	(expectedSize isNotNil and: [ receivedSize ~= expectedSize ]) ifTrue: [ self signalWrongSize ].
	isRemoteEnded := true.
	changed signalAll.
	isLocalEnded ifTrue: [ connection streamIsOver: self ignoring: false ]
]

{ #category : 'frames' }
H2Stream >> failWith: aFailure [
	"The bytes that nobody can use any more are dropped at once."

	failure ifNotNil: [ ^ self ].
	failure := aFailure.
	sendQueue removeAll.
	pendingHeaders removeAll.
	pendingTrailers := nil.
	isRemoteEnded ifFalse: [ receiveQueue removeAll ].
	changed signalAll
]

{ #category : 'accessing' }
H2Stream >> failure [
	"Why I ended before my messages were complete, or nil."

	^ failure
]

{ #category : 'sending' }
H2Stream >> finishBody [
	"After what a Zinc entity has written. Signals H2MalformedMessage when a trailer breaks a rule."

	| headers |
	trailersBlock ifNil: [ ^ self finishSending ].
	headers := trailersBlock value collect: [ :each | HPACKHeader name: each key asLowercase value: each value asString ] as: Array.
	self finishSendingWithTrailers: (H2Trailers from: headers) fields
]

{ #category : 'sending' }
H2Stream >> finishSending [
	"The body is complete."

	self when: [ true ] send: [ isSendingDone := true ]
]

{ #category : 'sending' }
H2Stream >> finishSendingWithTrailers: headers [
	"The body is complete, and these HPACKHeaders come after it."

	headers ifEmpty: [ ^ self finishSending ].
	self when: [ true ] send: [
			pendingTrailers := headers.
			isSendingDone := true ]
]

{ #category : 'private' }
H2Stream >> giveCredit: count [
	"Opens my window again, not for every few bytes."

	unreturnedCredit := unreturnedCredit + count.
	(isRemoteEnded or: [ self isClosed or: [ unreturnedCredit * 2 < connection limits streamWindow ] ]) ifTrue: [ ^ self ].
	receiveWindow := receiveWindow + unreturnedCredit.
	connection send: (H2WindowUpdateFrame streamId: id increment: unreturnedCredit).
	unreturnedCredit := 0
]

{ #category : 'frames' }
H2Stream >> growReceiveWindow: anInteger [

	receiveWindow := receiveWindow + anInteger
]

{ #category : 'frames' }
H2Stream >> growSendWindow: anInteger [
	"SETTINGS can also make it smaller."

	sendWindow := sendWindow + anInteger.
	connection streamCanWrite: self
]

{ #category : 'private' }
H2Stream >> hasLostBytes [

	^ failure isNotNil and: [ isRemoteEnded not ]
]

{ #category : 'sending' }
H2Stream >> hasTrailersToSend [

	^ trailersBlock isNotNil
]

{ #category : 'accessing' }
H2Stream >> id [

	^ id
]

{ #category : 'initialization' }
H2Stream >> initializeConnection: aConnection [

	self initialize.
	connection := aConnection.
	changed := H2Condition on: aConnection lock.
	sendQueue := H2ByteQueue new.
	receiveQueue := H2ByteQueue new.
	pendingHeaders := OrderedCollection new: 1.
	receivedSize := unreturnedCredit := 0.
	isOpened := isSendingDone := isLocalEnded := isRemoteEnded := isQueued := isReading := isGathering := isPartWritten := false.
	startedAt := Time millisecondClockValue.
	received := H2Progress new.
	sent := H2Progress new
		        least: aConnection limits stallBytes;
		        yourself.
	timeout := aConnection limits stallSeconds * 1000
]

{ #category : 'testing' }
H2Stream >> isClosed [

	^ failure isNotNil or: [ isLocalEnded and: [ isRemoteEnded ] ]
]

{ #category : 'testing' }
H2Stream >> isLocalEnded [

	^ isLocalEnded
]

{ #category : 'testing' }
H2Stream >> isOpened [

	^ isOpened
]

{ #category : 'frames' }
H2Stream >> isQueued [
	"Whether I wait for my turn to write, or for the window of the connection."

	^ isQueued
]

{ #category : 'frames' }
H2Stream >> isQueued: aBoolean [

	isQueued := aBoolean
]

{ #category : 'testing' }
H2Stream >> isRemoteEnded [

	^ isRemoteEnded
]

{ #category : 'testing' }
H2Stream >> isWaitingForMore [
	"Nothing is left to read, and somebody reads or I have sent all of my side."

	^ receiveQueue isEmpty and: [ isReading or: [ isSendingDone ] ]
]

{ #category : 'receiving' }
H2Stream >> isWithoutBody [
	"Whether the message is complete and nothing is left to read. Does not wait."

	^ isRemoteEnded and: [ receiveQueue isEmpty ]
]

{ #category : 'accessing' }
H2Stream >> milliseconds [
	"How long ago I began."

	^ Time millisecondsSince: startedAt
]

{ #category : 'frames' }
H2Stream >> needsConnectionWindow [
	"Whether all that I can write is a piece of a body."

	^ pendingHeaders isEmpty and: [ sendQueue isNotEmpty ]
]

{ #category : 'frames' }
H2Stream >> openAs: anInteger [
	"From now on I count as one of the open streams."

	id := anInteger.
	sendWindow := connection remoteSettings initialWindowSize.
	receiveWindow := connection initialReceiveWindow.
	received restart.
	sent restart
]

{ #category : 'printing' }
H2Stream >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: id;
		space;
		nextPutAll: self stateName;
		nextPut: $)
]

{ #category : 'private' }
H2Stream >> queueHeaders: headers endStream: aBoolean [
	"The lock is held."

	pendingHeaders addLast: headers.
	isSendingDone := aBoolean
]

{ #category : 'receiving' }
H2Stream >> readInto: aByteArray startingAt: anInteger count: count [
	"Waits until there is a byte. Answers how many there were, and 0 only at the end of the body. Signals H2StreamEnded when the body ends before it is complete."

	count = 0 ifTrue: [ ^ 0 ].
	^ self
		  whenReceived: [ receiveQueue isNotEmpty or: [ isRemoteEnded ] ]
		  do: [ self takeInto: aByteArray startingAt: anInteger count: (count min: receiveQueue size) ]
]

{ #category : 'accessing' }
H2Stream >> readSize [
	"The bytes of the body that somebody has read."

	^ connection lock critical: [ receivedSize - receiveQueue size ]
]

{ #category : 'frames' }
H2Stream >> receiveData: aFrame [
	"The window can be negative, when my settings have made it smaller than what was on its way. Then only an empty frame fits."

	| bytes |
	isRemoteEnded ifTrue: [ self signalClosed ].
	self checkDataAllowed.
	aFrame payloadSize > (receiveWindow max: 0) ifTrue: [
		H2StreamError signalCode: H2ErrorCode flowControlError text: 'DATA does not fit in the window of the stream' streamId: id ].
	receiveWindow := receiveWindow - aFrame payloadSize.
	bytes := aFrame bytes.
	receivedSize := receivedSize + bytes size.
	(expectedSize isNotNil and: [ receivedSize > expectedSize ]) ifTrue: [ self signalWrongSize ].
	self countReceived: bytes size.
	receiveQueue nextPutAll: bytes startingAt: 1 count: bytes size.
	aFrame isEndOfStream ifTrue: [ self endRemote ].
	aFrame paddingSize > 0 ifTrue: [ self giveCredit: aFrame paddingSize ].
	changed signalAll
]

{ #category : 'frames' }
H2Stream >> receiveHeaders: headers endStream: aBoolean [

	self subclassResponsibility
]

{ #category : 'frames' }
H2Stream >> receiveLargeHeadersEndStream: aBoolean [
	"There were more headers than my limits allow, so nobody has kept them."

	H2StreamError signalCode: H2ErrorCode enhanceYourCalm text: 'The headers are too large' streamId: id
]

{ #category : 'frames' }
H2Stream >> receiveReset: aFrame [

	| text |
	text := 'The other side has ended the stream: ' , aFrame detail.
	self failWith: (aFrame code = H2ErrorCode refusedStream
			 ifTrue: [ H2StreamEnded unprocessedCode: aFrame code text: text ]
			 ifFalse: [ H2StreamEnded code: aFrame code text: text ]).
	connection streamIsOver: self ignoring: false
]

{ #category : 'frames' }
H2Stream >> receiveTrailers: headers endStream: aBoolean [
	"RFC 9113, 8.1"

	isRemoteEnded ifTrue: [ self signalClosed ].
	aBoolean ifFalse: [ H2StreamError protocolError: 'Trailers do not end the stream' streamId: id ].
	trailers := H2Trailers from: headers.
	self endRemote
]

{ #category : 'accessing' }
H2Stream >> receiveWindow [

	^ receiveWindow
]

{ #category : 'frames' }
H2Stream >> receiveWindowUpdate: aFrame [

	aFrame increment = 0 ifTrue: [ H2StreamError protocolError: 'WINDOW_UPDATE without an increment' streamId: id ].
	sendWindow + aFrame increment > H2Settings largestWindowSize ifTrue: [
		H2StreamError signalCode: H2ErrorCode flowControlError text: 'The window of the stream is too large' streamId: id ].
	self growSendWindow: aFrame increment
]

{ #category : 'accessing' }
H2Stream >> receivedSize [
	"The bytes of the body that have come."

	^ receivedSize
]

{ #category : 'ending' }
H2Stream >> resetWith: aFailure [
	"Tells the other side with the code of the failure. Does nothing when I am already closed."

	connection lock critical: [ self isClosed ifFalse: [ connection reset: self because: aFailure ] ]
]

{ #category : 'sending' }
H2Stream >> sendHeaders: headers endStream: aBoolean [
	"The headers are HPACKHeaders. With true there is no body and there are no trailers."

	self when: [ true ] send: [ self queueHeaders: headers endStream: aBoolean ]
]

{ #category : 'sending' }
H2Stream >> sendTogether: aBlock [
	"What the block sends goes to the network when the block ends, and not after each message. Headers, a small body and trailers then cost one write instead of three. When my queue is full, all goes out from then on, for else nobody would make room. Answers the value of the block."

	isGathering ifTrue: [ ^ aBlock value ].
	isGathering := true.
	^ aBlock ensure: [ connection lock critical: [ self stopGathering ] ]
]

{ #category : 'accessing' }
H2Stream >> sendWindow [
	"How many bytes the other side accepts now. SETTINGS can make it negative."

	^ sendWindow
]

{ #category : 'frames' }
H2Stream >> signalClosed [

	H2StreamError signalCode: H2ErrorCode streamClosed text: 'A frame came after the end of the stream' streamId: id
]

{ #category : 'private' }
H2Stream >> signalNotSent [
	"Why nothing more can be sent."

	isSendingDone ifTrue: [ self error: 'The message is already complete' ].
	failure signalAgain
]

{ #category : 'frames' }
H2Stream >> signalWrongSize [
	"RFC 9113, 8.1.1"

	H2StreamError protocolError: 'The body has another size than its content-length' streamId: id
]

{ #category : 'private' }
H2Stream >> startReading [
	"Somebody waits for me from now on."

	received restart
]

{ #category : 'accessing' }
H2Stream >> stateName [
	"RFC 9113, 5.1"

	isOpened ifFalse: [ ^ 'idle' ].
	(failure isNotNil or: [ isLocalEnded and: [ isRemoteEnded ] ]) ifTrue: [ ^ 'closed' ].
	isLocalEnded ifTrue: [ ^ 'half-closed (local)' ].
	^ isRemoteEnded
		  ifTrue: [ 'half-closed (remote)' ]
		  ifFalse: [ 'open' ]
]

{ #category : 'private' }
H2Stream >> stopGathering [

	isGathering ifFalse: [ ^ self ].
	isGathering := false.
	sent restart.
	connection streamCanWrite: self
]

{ #category : 'receiving' }
H2Stream >> stopReading [
	"Nobody needs the rest of the body."

	
]

{ #category : 'private' }
H2Stream >> takeInto: aByteArray startingAt: anInteger count: count [

	receiveQueue next: count into: aByteArray startingAt: anInteger.
	self giveCredit: count.
	^ count
]

{ #category : 'accessing' }
H2Stream >> timeLimit: milliseconds [
	"I end so many milliseconds after I began, whatever happens. Who still reads or writes then gets an H2Timeout, and the other side a RST_STREAM. nil sets no limit. On a client, my connection looks at the limit from the moment when I have headers."

	timeLimit := milliseconds
]

{ #category : 'accessing' }
H2Stream >> timeout: milliseconds [

	timeout := milliseconds
]

{ #category : 'accessing' }
H2Stream >> trailers [
	"The headers that came after the body, an H2Trailers. nil when there are none, or not yet."

	^ trailers
]

{ #category : 'sending' }
H2Stream >> trailersToSend: aBlock [
	"What comes after the body that a Zinc entity writes: the block answers associations, such as { 'x-checksum' -> sum asString }. It runs once the body is written."

	trailersBlock := aBlock
]

{ #category : 'accessing' }
H2Stream >> unreadSize [
	"The bytes of the body that have come and that nobody has read."

	^ receiveQueue size
]

{ #category : 'accessing' }
H2Stream >> unsentSize [
	"The bytes of the body that wait to be sent."

	^ sendQueue size
]

{ #category : 'frames' }
H2Stream >> waitingSince [
	"When the other side did enough for the last time while I waited for it, or nil when I do not wait. A body whose window is open only waits for the network and for the other streams."

	(sendQueue isNotEmpty and: [ isGathering not ]) ifTrue: [
			^ sendWindow > 0
				  ifTrue: [ sent at max: connection takenAt ]
				  ifFalse: [ sent at ] ].
	^ (isRemoteEnded not and: [ self isWaitingForMore ]) ifTrue: [ received at max: sent at ]
]

{ #category : 'private' }
H2Stream >> when: conditionBlock send: aBlock [
	"The failure is signaled once the lock is free, for its handlers are code of the user. When I stop gathering, my connection looks at me and can end me: then there is nothing to wait for."

	| isSent |
	isSent := changed
		          when: [
				          isSendingDone or: [
						          failure isNotNil or: [
								          conditionBlock value or: [
										          self stopGathering.
										          failure isNotNil ] ] ] ]
		          do: [
				          (isSendingDone or: [ failure isNotNil ]) not and: [
						          sendQueue isEmpty ifTrue: [ sent restart ].
						          aBlock value.
						          connection streamCanWrite: self.
						          true ] ]
		          within: nil
		          ifTimedOut: [ false ].
	isSent ifFalse: [ self signalNotSent ]
]

{ #category : 'private' }
H2Stream >> whenReceived: conditionBlock do: aBlock [
	"What was complete before the stream failed can still be read."

	| result |
	result := [
		          changed
			          when: [
					          isReading ifFalse: [
							          isReading := true.
							          self startReading ].
					          self hasLostBytes or: conditionBlock ]
			          do: [
					          self hasLostBytes
						          ifTrue: [ nil ]
						          ifFalse: [ aBlock value ] ]
			          within: nil
			          ifTimedOut: [ nil ] ] ensure: [ isReading := false ].
	^ result ifNil: [ failure signalAgain ]
]

{ #category : 'frames' }
H2Stream >> write [
	"My turn: my headers, one piece of the body, and the end when that was all."

	[ pendingHeaders isNotEmpty ] whileTrue: [
			| headers |
			headers := pendingHeaders removeFirst.
			isOpened := true.
			self
				writeHeaders: headers
				endStream: (pendingHeaders isEmpty and: [ sendQueue isEmpty and: [ pendingTrailers isNil and: [ isSendingDone ] ] ]) ].
	sendQueue isNotEmpty ifTrue: [ self writeData ].
	(isSendingDone and: [ sendQueue isEmpty and: [ isLocalEnded not ] ]) ifFalse: [ ^ self ].
	pendingTrailers ifNil: [ self writeData: #[  ] endStream: true ] ifNotNil: [ self writeHeaders: pendingTrailers endStream: true ]
]

{ #category : 'sending' }
H2Stream >> write: aByteArray [

	self write: aByteArray startingAt: 1 count: aByteArray size
]

{ #category : 'sending' }
H2Stream >> write: aByteArray startingAt: anInteger count: count [
	"Waits while my queue is full. Signals H2StreamEnded when nobody takes it any more."

	| written limit |
	written := 0.
	limit := connection limits sendBufferSize.
	[ written < count ] whileTrue: [
			self when: [ sendQueue size < limit ] send: [
					| size |
					size := count - written min: limit - sendQueue size.
					sendQueue nextPutAll: aByteArray startingAt: anInteger + written count: size.
					written := written + size.
					isPartWritten := written < count ] ]
]

{ #category : 'frames' }
H2Stream >> writeData [

	| count bytes |
	count := (sendQueue size min: sendWindow) min: connection sendWindow.
	count := count min: H2Frame maximumSize.
	count > 0 ifFalse: [ ^ self ].
	connection checkPieceOf: count from: sendQueue size.
	bytes := ByteArray new: count.
	sendQueue next: count into: bytes startingAt: 1.
	self writeData: bytes endStream: (sendQueue isEmpty and: [ isSendingDone and: [ pendingTrailers isNil ] ]).
	changed signalAll
]

{ #category : 'frames' }
H2Stream >> writeData: aByteArray endStream: aBoolean [

	sendWindow := sendWindow - aByteArray size.
	sendQueue isEmpty ifTrue: [ sent restart ] ifFalse: [ sent add: aByteArray size ].
	connection writeData: aByteArray of: self endStream: aBoolean.
	aBoolean ifTrue: [ self endLocal ]
]

{ #category : 'frames' }
H2Stream >> writeHeaders: headers endStream: aBoolean [

	connection writeHeaders: headers of: self endStream: aBoolean.
	aBoolean ifTrue: [ self endLocal ]
]
