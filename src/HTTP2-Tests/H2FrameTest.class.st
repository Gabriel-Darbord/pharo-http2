"
I test how frames are written and read.
"
Class {
	#name : 'H2FrameTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'helpers' }
H2FrameTest >> bytesOf: aFrame [

	| buffer |
	buffer := H2Buffer new.
	aFrame writeOn: buffer.
	^ buffer contents
]

{ #category : 'helpers' }
H2FrameTest >> read: aByteArray [
	"The first frame in these bytes."

	| ends |
	ends := H2MemoryTransport pair.
	ends first send: aByteArray count: aByteArray size within: 1.
	ends first close.
	^ (H2RawPeer on: ends second) next
]

{ #category : 'tests' }
H2FrameTest >> testData [

	| bytes frame |
	bytes := self bytesOf: (H2DataFrame streamId: 5 bytes: #[ 1 2 3 ] endStream: true).
	self assert: bytes equals: #[ 0 0 3 0 1 0 0 0 5 1 2 3 ].
	frame := self read: bytes.
	self assert: frame streamId equals: 5.
	self assert: frame bytes equals: #[ 1 2 3 ].
	self assert: frame isEndOfStream
]

{ #category : 'tests' }
H2FrameTest >> testGoAway [

	| frame |
	frame := self read: (self bytesOf: (H2GoAwayFrame lastStreamId: 7 code: H2ErrorCode enhanceYourCalm text: 'Too much')).
	self assert: frame lastStreamId equals: 7.
	self assert: frame code equals: H2ErrorCode enhanceYourCalm.
	self assert: frame text equals: 'Too much'
]

{ #category : 'tests' }
H2FrameTest >> testHeadersInPieces [
	"A block that does not fit in one frame."

	| block frame |
	block := ByteArray new: 40000 withAll: 7.
	frame := self read: (self bytesOf: (H2HeadersFrame streamId: 1 block: block endStream: true)).
	self assert: frame block equals: block.
	self assert: frame isEndOfStream
]

{ #category : 'tests' }
H2FrameTest >> testHeadersWithPriority [

	| frame |
	frame := H2Frame
		         type: 1
		         flags: 16r2C
		         streamId: 1
		         payload: #[ 1 0 0 0 1 200 9 8 0 ].
	self assert: frame block equals: #[ 9 8 ].
	self assert: frame dependsOnItself
]

{ #category : 'tests' }
H2FrameTest >> testPaddingCounts [

	| frame |
	frame := H2Frame
		         type: 0
		         flags: 8
		         streamId: 1
		         payload: #[ 2 7 0 0 ].
	self assert: frame bytes equals: #[ 7 ].
	self assert: frame payloadSize equals: 4
]

{ #category : 'tests' }
H2FrameTest >> testReaderDoesNotPauseAfterItHasWaited [
	"Neither the time before the first frame, in which a handshake of TLS can be, nor the time in the transport is work of the reader."

	| ends ping reader milliseconds |
	ends := H2WaitingTransport pair.
	ping := #[ 0 0 8 6 0 0 0 0 0 0 0 0 0 0 0 0 0 ].
	reader := H2FrameReader connection: nil transport: ends second limits: H2Limits new.
	60 milliSeconds wait.
	milliseconds := (1 to: 5) collect: [ :each |
			                ends first send: ping count: ping size within: 1.
			                [ reader next ] timeToRun asMilliSeconds ].
	self assert: milliseconds min < 80 description: milliseconds printString
]

{ #category : 'tests' }
H2FrameTest >> testReaderLetsLowerPrioritiesRun [
	"This test has a lower priority than the reader, as the handlers have. When it goes on before all frames are read, the reader has let it. So there are frames for much longer than the reader keeps the processor."

	| ends ping pings count reader isDone process |
	ends := H2MemoryTransport pair.
	ping := #[ 0 0 8 6 0 0 0 0 0 0 0 0 0 0 0 0 0 ].
	pings := ByteArray streamContents: [ :stream | 100000 timesRepeat: [ stream nextPutAll: ping ] ].
	20 timesRepeat: [ ends first send: pings count: pings size within: 1 ].
	count := 20 * 100000.
	reader := H2FrameReader connection: nil transport: ends second limits: H2Limits new.
	isDone := false.
	process := [
		           count timesRepeat: [ reader next ].
		           isDone := true ] forkAt: Processor activePriority + 1.
	self deny: isDone.
	process terminate
]

{ #category : 'tests' }
H2FrameTest >> testRecordsShowNoContent [

	| record |
	record := H2FrameRecord sent: (H2DataFrame streamId: 5 bytes: 'secret' asByteArray endStream: true).
	self assert: record printString equals: '-> DATA stream 5, 6 bytes, end of stream'
]

{ #category : 'tests' }
H2FrameTest >> testResetAndPing [

	self assert: (self read: (self bytesOf: (H2ResetFrame streamId: 7 code: 8))) code equals: 8.
	self assert: (self read: (self bytesOf: (H2PingFrame payload: #[ 1 2 3 4 5 6 7 8 ]))) payload equals: #[ 1 2 3 4 5 6 7 8 ]
]

{ #category : 'tests' }
H2FrameTest >> testSettings [

	| bytes |
	bytes := self bytesOf: (H2SettingsFrame entries: { (4 -> 16r01020304) }).
	self assert: bytes equals: #[ 0 0 6 4 0 0 0 0 0 0 4 1 2 3 4 ].
	self assert: (self read: bytes) entries equals: { (4 -> 16r01020304) }.
	self assert: (self read: (self bytesOf: H2SettingsFrame acknowledgment)) isAcknowledgment
]

{ #category : 'tests' }
H2FrameTest >> testTooMuchPadding [

	self
		type: 0
		flags: 8
		stream: 1
		payload: #[ 3 7 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode protocolError.
	self
		type: 1
		flags: 16r28
		stream: 1
		payload: #[ 3 0 0 0 0 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode protocolError.
	self
		type: 0
		flags: 8
		stream: 1
		payload: #[  ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError
]

{ #category : 'tests' }
H2FrameTest >> testWindowUpdateIgnoresTheReservedBit [

	| frame |
	frame := H2Frame
		         type: 8
		         flags: 0
		         streamId: 1
		         payload: #[ 128 0 0 5 ].
	self assert: frame increment equals: 5
]

{ #category : 'tests' }
H2FrameTest >> testWrongSizes [

	self
		type: 3
		flags: 0
		stream: 1
		payload: #[ 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 4
		flags: 0
		stream: 0
		payload: #[ 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 4
		flags: 1
		stream: 0
		payload: #[ 0 0 0 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 6
		flags: 0
		stream: 0
		payload: #[ 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 7
		flags: 0
		stream: 0
		payload: #[ 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 8
		flags: 0
		stream: 0
		payload: #[ 0 0 0 ]
		fails: H2ConnectionError
		with: H2ErrorCode frameSizeError.
	self
		type: 2
		flags: 0
		stream: 1
		payload: #[ 0 0 0 ]
		fails: H2StreamError
		with: H2ErrorCode frameSizeError
]

{ #category : 'tests' }
H2FrameTest >> testWrongStreams [
	"Some frames belong to a stream, and the others to the connection."

	#( 0 1 2 3 9 ) do: [ :each |
			self
				type: each
				flags: 0
				stream: 0
				payload: (ByteArray new: 5)
				fails: H2ConnectionError
				with: H2ErrorCode protocolError ].
	#( 4 6 7 ) do: [ :each |
			self
				type: each
				flags: 0
				stream: 1
				payload: (ByteArray new: 8)
				fails: H2ConnectionError
				with: H2ErrorCode protocolError ]
]

{ #category : 'helpers' }
H2FrameTest >> type: typeCode flags: flags stream: streamId payload: aByteArray fails: errorClass with: aCode [

	self
		should: [
				H2Frame
					type: typeCode
					flags: flags
					streamId: streamId
					payload: aByteArray ]
		raise: errorClass
		withExceptionDo: [ :error | self assert: (H2ErrorCode nameOf: error code) equals: (H2ErrorCode nameOf: aCode) ]
]
