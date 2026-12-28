"
I read the requests of a connection that speaks HTTP/1.1, one after the other. I answer them as the frames that the same request is in HTTP/2, so the connection needs to know nothing of the other form.

	(H1RequestReader connection: connection transport: transport limits: limits) next headers

The limits say how large the headers can be. I count the lines as they come, and then the headers that they become, as HTTP/2 counts them. H1Refusal says that a request cannot be read, or is too large.

I read the next request only when the one before has its answer, and a body only when there is room for it. The connection waits for both.

- streamId: the number that the request has as a stream;
- scanned: how many bytes that wait have no end of a line;
- headSize: how much the lines that I read now count, all together;
- rest: how many bytes are left of the body, or of the chunk when the body comes in chunks. nil before the first chunk;
- isBodyOver: nothing more belongs to the request;
- isOld: the client speaks HTTP/1.0;
- isLast: the client asks nothing after this request;
- connectionOptions: the names in the Connection headers of the request, a Set. Trailers with these names concern only this connection too.

"
Class {
	#name : 'H1RequestReader',
	#superclass : 'H2FrameReader',
	#instVars : [
		'streamId',
		'scanned',
		'headSize',
		'rest',
		'isChunked',
		'isBodyOver',
		'isOld',
		'isLast',
		'connectionOptions'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'private' }
H1RequestReader >> chunkSizeIn: aString [
	"What comes behind a semicolon means nothing to me."

	| digits |
	digits := (aString copyUpTo: $;) trimRight asUppercase.
	((digits size between: 1 and: 15) and: [ digits allSatisfy: [ :each | '0123456789ABCDEF' includes: each ] ]) ifFalse: [
		H1Refusal status: 400 text: 'The size of a chunk is wrong' ].
	^ Integer readFrom: digits base: 16
]

{ #category : 'private' }
H1RequestReader >> endOfLine [
	"Where the next LF is, or nil. No byte is looked at twice, for a client can send them one by one."

	start + scanned to: stop do: [ :index | (bytes at: index) = 10 ifTrue: [ ^ index ] ].
	scanned := self available.
	^ nil
]

{ #category : 'private' }
H1RequestReader >> frameOf: headers [

	^ (H2HeadersFrame streamId: streamId block: #[  ] endStream: isBodyOver)
		  headers: headers;
		  yourself
]

{ #category : 'initialization' }
H1RequestReader >> initializeConnection: aConnection transport: aTransport limits: aLimits [

	super initializeConnection: aConnection transport: aTransport limits: aLimits.
	streamId := -1.
	scanned := headSize := 0.
	isBodyOver := true.
	isChunked := isOld := isLast := false
]

{ #category : 'testing' }
H1RequestReader >> isFinished [
	"Whether the client has said all that it wants to say."

	^ isLast and: [ isBodyOver ]
]

{ #category : 'testing' }
H1RequestReader >> isForConnection: aName [
	"Whether the Connection headers of this request name it. When a new version is loaded in the middle of a request, nobody has kept them, and I have nil."

	^ connectionOptions isNotNil and: [ connectionOptions includes: aName ]
]

{ #category : 'testing' }
H1RequestReader >> isFull [
	"Whether enough of the next request waits already."

	^ self available >= self class firstSize
]

{ #category : 'testing' }
H1RequestReader >> isLastRequest [
	"Whether the client asks nothing after the last request."

	^ isLast
]

{ #category : 'testing' }
H1RequestReader >> isOld [
	"Whether the client of the last request speaks HTTP/1.0."

	^ isOld
]

{ #category : 'reading' }
H1RequestReader >> next [
	"The headers of the next request, or a piece of the body of this one, or its trailers."

	startedAt := nil.
	isBodyOver ifFalse: [ ^ self nextPiece ].
	connection waitForAnswer.
	^ self nextRequest
]

{ #category : 'private' }
H1RequestReader >> nextHeadLine [
	"Each header counts 32 bytes more than it has (RFC 9113, 6.5.2). All lines together have to come in time."

	| line |
	line := self nextLineUpTo: limits maximumHeaderListSize - headSize ifLonger: 431.
	startedAt ifNil: [ startedAt := Time millisecondClockValue ].
	headSize := headSize + line size + 32.
	^ line
]

{ #category : 'private' }
H1RequestReader >> nextLineUpTo: anInteger ifLonger: aStatus [
	"Without its end, which is CR LF and nothing else: programs that take different ends would not see the same request."

	| end line |
	scanned := 0.
	[ (end := self endOfLine) isNil ] whileTrue: [
			self available - 1 > anInteger ifTrue: [ self refuseLineWith: aStatus ].
			self receiveMore: self available + 1 ].
	end - start - 1 > anInteger ifTrue: [ self refuseLineWith: aStatus ].
	(end > start and: [ (bytes at: end - 1) = 13 ]) ifFalse: [ H1Refusal status: 400 text: 'A line does not end with CR LF' ].
	line := (bytes copyFrom: start to: end - 2) asString.
	start := end + 1.
	^ line
]

{ #category : 'private' }
H1RequestReader >> nextPiece [

	| room size piece |
	room := connection waitForRoom.
	isChunked ifTrue: [
			self startChunk.
			rest = 0 ifTrue: [ ^ self nextTrailers ] ].
	self require: 1.
	size := (self available min: rest) min: (room min: H2Frame maximumSize).
	piece := bytes copyFrom: start to: start + size - 1.
	start := start + size.
	rest := rest - size.
	isBodyOver := isChunked not and: [ rest = 0 ].
	^ H2DataFrame streamId: streamId bytes: piece endStream: isBodyOver
]

{ #category : 'private' }
H1RequestReader >> nextRequest [
	"The lines were counted as they came. The headers that they become can count more, for the first line becomes several."

	| head headers |
	head := self readHead.
	isOld := head isOld.
	isLast := head isLast.
	isChunked := head isChunked.
	connectionOptions := head connectionOptions asSet.
	rest := isChunked ifFalse: [ head contentLength ].
	isBodyOver := rest = 0.
	headers := head headersWithScheme: (transport isSecure
			            ifTrue: [ 'https' ]
			            ifFalse: [ 'http' ]).
	(headers sumNumbers: [ :each | each size ]) > limits maximumHeaderListSize ifTrue: [ self refuseLineWith: 431 ].
	streamId := streamId + 2.
	startedAt := nil.
	^ self frameOf: headers
]

{ #category : 'private' }
H1RequestReader >> nextTrailers [
	"What comes behind the last chunk, mostly nothing."

	| trailers line |
	headSize := 0.
	trailers := OrderedCollection new.
	[ (line := self nextHeadLine) isEmpty ] whileFalse: [
			| field |
			field := H1RequestHead fieldIn: line.
			(self isForConnection: field key) ifFalse: [ trailers add: (HPACKHeader name: field key value: field value) ] ].
	isBodyOver := true.
	startedAt := nil.
	^ trailers ifEmpty: [ H2DataFrame streamId: streamId bytes: #[  ] endStream: true ] ifNotEmpty: [ self frameOf: trailers ]
]

{ #category : 'private' }
H1RequestReader >> readHead [
	"An empty line can come first, for some clients send one after a body (RFC 9112, 2.2)."

	| line head |
	headSize := 0.
	[ (line := self nextHeadLine) isEmpty ] whileTrue.
	head := H1RequestHead line: line.
	[ (line := self nextHeadLine) isEmpty ] whileFalse: [ head addLine: line ].
	^ head
]

{ #category : 'reading' }
H1RequestReader >> receiveAhead [
	"While the answer to this request is on its way. It tells me too that the client has left. The time for the next request does not begin yet."

	self receiveMore: self available + 1.
	startedAt := nil
]

{ #category : 'private' }
H1RequestReader >> refuseLineWith: aStatus [

	H1Refusal status: aStatus text: 'A line, or all headers together, are too long'
]

{ #category : 'private' }
H1RequestReader >> startChunk [
	"Reads the end of the chunk before, and the size of the next (RFC 9112, 7.1)."

	rest = 0 ifTrue: [
			self nextLineUpTo: 0 ifLonger: 400.
			rest := nil ].
	rest ifNil: [ rest := self chunkSizeIn: (self nextLineUpTo: 256 ifLonger: 400) ]
]

{ #category : 'initialization' }
H1RequestReader >> startWith: aByteArray [
	"What another reader has taken from the transport and not used."

	self makeRoomFor: aByteArray size.
	bytes
		replaceFrom: 1
		to: aByteArray size
		with: aByteArray
		startingAt: 1.
	stop := aByteArray size
]
