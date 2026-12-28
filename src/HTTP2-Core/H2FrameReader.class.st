"
I read the frames of a connection, one after the other. I refuse a frame that is too large before I read it, and put the pieces of a block of headers together.

A block that never ends would fill the memory (CVE-2024-27316). So the limits of the connection say how large it can be, and in how many CONTINUATION frames it can come.

When nothing has come yet I ask the connection to wait, for it knows how long.

- busyMilliseconds: how long the frames have kept the processor, since I last waited;
- resumedAt: when the transport last gave me bytes, or when I last waited. nil before the first time.

"
Class {
	#name : 'H2FrameReader',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'transport',
		'limits',
		'bytes',
		'start',
		'stop',
		'startedAt',
		'resumedAt',
		'busyMilliseconds'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'instance creation' }
H2FrameReader class >> connection: aConnection transport: aTransport limits: limits [

	^ self basicNew initializeConnection: aConnection transport: aTransport limits: limits
]

{ #category : 'accessing' }
H2FrameReader class >> firstSize [
	"A connection that says little needs little memory."

	^ 4096
]

{ #category : 'accessing' }
H2FrameReader class >> largestSize [

	^ 65536
]

{ #category : 'private' }
H2FrameReader >> available [

	^ stop - start + 1
]

{ #category : 'private' }
H2FrameReader >> giveWay [
	"The other side is faster than I am, so I never wait for it. The other connections and the process that writes get their turn here. The handlers have a lower priority than I have. So after 20 ms of work they get some time too, half as much as I had."

	busyMilliseconds < 20 ifTrue: [ ^ Processor yield ].
	(busyMilliseconds // 2 min: 50) milliSeconds wait.
	self noteWait
]

{ #category : 'initialization' }
H2FrameReader >> initializeConnection: aConnection transport: aTransport limits: aLimits [

	self initialize.
	connection := aConnection.
	transport := aTransport.
	limits := aLimits.
	bytes := ByteArray new: self class firstSize.
	start := 1.
	stop := 0.
	busyMilliseconds := 0
]

{ #category : 'private' }
H2FrameReader >> makeRoomFor: count [
	"Moves the bytes that wait to the front. When the last read has filled all of my room, more was probably there, and I get more room."

	| size larger |
	(stop < bytes size and: [ start + count - 1 <= bytes size ]) ifTrue: [ ^ self ].
	size := self available.
	larger := (count > bytes size or: [ stop = bytes size and: [ bytes size < self class largestSize ] ])
		          ifTrue: [ ByteArray new: (bytes size * 4 max: count) ]
		          ifFalse: [ bytes ].
	larger
		replaceFrom: 1
		to: size
		with: bytes
		startingAt: start.
	bytes := larger.
	start := 1.
	stop := size
]

{ #category : 'reading' }
H2FrameReader >> next [
	"Waits for the next frame. Signals H2ConnectionError or H2StreamError when it is wrong, and H2TransportError when nothing more comes."

	| frame |
	startedAt := nil.
	frame := self nextRaw.
	frame isStartOfBlock ifTrue: [ self readRestOf: frame ].
	startedAt := nil.
	^ frame
]

{ #category : 'private' }
H2FrameReader >> nextContinuationOf: streamId [

	| frame |
	frame := [ self nextRaw ]
		         on: H2StreamError
		         do: [ :error | H2ConnectionError signalCode: error code text: error messageText ].
	(frame isContinuation and: [ frame streamId = streamId ]) ifFalse: [
		H2ConnectionError protocolError: 'Another frame came before the end of a block of headers' ].
	^ frame
]

{ #category : 'reading' }
H2FrameReader >> nextRaw [

	| size payload typeCode flags streamId |
	self require: H2Frame headerSize.
	size := ((bytes at: start) bitShift: 16) + (self uint16At: start + 1).
	size > H2Frame maximumSize ifTrue: [ H2ConnectionError frameSizeError: 'A frame is larger than 16384 bytes' ].
	self require: H2Frame headerSize + size.
	typeCode := bytes at: start + 3.
	flags := bytes at: start + 4.
	streamId := ((self uint16At: start + 5) bitAnd: 16r7FFF) << 16 + (self uint16At: start + 7).
	start := start + H2Frame headerSize.
	payload := bytes copyFrom: start to: start + size - 1.
	start := start + size.
	^ [
		  H2Frame
			  type: typeCode
			  flags: flags
			  streamId: streamId
			  payload: payload ]
		  on: H2ProtocolError
		  do: [ :error |
				  connection
					  noteRefusedType: typeCode
					  flags: flags
					  streamId: streamId
					  size: size.
				  error pass ]
]

{ #category : 'private' }
H2FrameReader >> noteWait [

	busyMilliseconds := 0.
	resumedAt := Time millisecondClockValue
]

{ #category : 'private' }
H2FrameReader >> readRestOf: aHeadersFrame [
	"No other frame can come before the block has ended (RFC 9113, 6.10)."

	| pieces size |
	size := aHeadersFrame payloadSize.
	pieces := OrderedCollection with: aHeadersFrame block.
	startedAt ifNil: [ startedAt := Time millisecondClockValue ].
	[
		| frame |
		frame := self nextContinuationOf: aHeadersFrame streamId.
		pieces add: frame fragment.
		size := size + frame payloadSize.
		(pieces size > limits maximumContinuations or: [ size > (limits maximumHeaderListSize * 4) ]) ifTrue: [
			H2ConnectionError enhanceYourCalm: 'A block of headers does not end' ].
		frame isEndOfBlock ] whileFalse.
	aHeadersFrame endBlock: (ByteArray streamContents: [ :stream | pieces do: [ :each | stream nextPutAll: each ] ])
]

{ #category : 'private' }
H2FrameReader >> receiveMore: count [
	"The time in the transport is no work of mine, for some transports wait."

	| received |
	resumedAt ifNotNil: [ busyMilliseconds := busyMilliseconds + (Time millisecondsSince: resumedAt) ].
	self makeRoomFor: count.
	received := transport receiveInto: bytes startingAt: stop + 1.
	resumedAt := Time millisecondClockValue.
	stop := stop + received.
	received > 0 ifTrue: [ ^ self giveWay ].
	transport isOpen ifFalse: [ H2TransportError signal: 'The other side has closed the connection' ].
	(startedAt isNil and: [ self available > 0 ]) ifTrue: [ startedAt := resumedAt ].
	connection waitForInput.
	self noteWait
]

{ #category : 'private' }
H2FrameReader >> require: count [
	"Waits until so many bytes are there."

	[ self available < count ] whileTrue: [ self receiveMore: count ]
]

{ #category : 'reading' }
H2FrameReader >> skipPreface: aByteArray [
	"What a client says first (RFC 9113, 3.4). It is compared as it comes, so that somebody who speaks something else is not waited for."

	aByteArray withIndexDo: [ :byte :index |
			self require: index.
			(bytes at: start + index - 1) = byte ifFalse: [ H2ConnectionError protocolError: 'The client does not speak HTTP/2' ] ].
	start := start + aByteArray size.
	startedAt := nil
]

{ #category : 'accessing' }
H2FrameReader >> startedAt [
	"When a frame, or a block of headers, began that is not complete. nil when there is none."

	^ startedAt
]

{ #category : 'testing' }
H2FrameReader >> startsWith: aByteArray [
	"Waits for so many bytes, or for the first that is different. They stay."

	aByteArray withIndexDo: [ :byte :index |
			self require: index.
			(bytes at: start + index - 1) = byte ifFalse: [ ^ false ] ].
	^ true
]

{ #category : 'private' }
H2FrameReader >> uint16At: anInteger [

	^ ((bytes at: anInteger) bitShift: 8) + (bytes at: anInteger + 1)
]

{ #category : 'private' }
H2FrameReader >> unreadBytes [
	"What has come and that I have not used."

	^ bytes copyFrom: start to: stop
]
