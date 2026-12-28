"
I am one side of an HTTP/2 connection (RFC 9113). Many streams share me. My subclasses are the two sides, H2ClientConnection and H2ServerConnection.

I have two processes. One reads frames and hands them out. The other one writes, and takes turns between the streams, so that a large body does not hold up the small ones. What concerns the connection goes before the bodies.

What the other side does wrong ends its stream with RST_STREAM, or ends me with GOAWAY, with the error that the RFC names. Nothing of it reaches another connection. H2Limits says how much I accept.

I end in two ways. #drain lets the open streams finish, takes no other, and then closes. #stop ends everything at once.

All that changes in me and in my streams changes while my lock is held, and nothing waits while it holds it. No code of a user runs while it is held.

- bodies: since when the windows let too little of the bodies go. All my streams share one of them.

#recentFrames answers the last frames in both directions. An H2FrameLog in #log: gets all of them.
"
Class {
	#name : 'H2Connection',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'limits',
		'lock',
		'reader',
		'decoder',
		'encoder',
		'remoteSettings',
		'streams',
		'closedStreams',
		'lastRemoteStreamId',
		'sendWindow',
		'receiveWindow',
		'buffer',
		'controlFrames',
		'readyStreams',
		'waitingStreams',
		'work',
		'isWriterIdle',
		'writerDone',
		'readerProcess',
		'writerProcess',
		'nuisances',
		'smallFrames',
		'isEstablished',
		'isDraining',
		'isEnding',
		'isOver',
		'failure',
		'openedAt',
		'readAt',
		'pingedAt',
		'streamsAt',
		'recentFrames',
		'log',
		'changed',
		'unlogged',
		'checkedAt',
		'isFirstFrame',
		'isAcknowledged',
		'number',
		'isPeerLeaving',
		'windowUpdatesLeft',
		'sentSinceReceived',
		'bodies',
		'pingsLeft'
	],
	#classInstVars : [
		'lastNumber'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
H2Connection class >> batchSize [
	"So many bytes go to the network at a time, or a frame more."

	^ 65536
]

{ #category : 'accessing' }
H2Connection class >> maximumPingsLeft [
	"What I have sent long ago does not pay for a flood now."

	^ 1000
]

{ #category : 'accessing' }
H2Connection class >> nextNumber [
	"Tells the connections of one kind apart, in a log."

	^ lastNumber := (lastNumber ifNil: [ 0 ]) + 1
]

{ #category : 'instance creation' }
H2Connection class >> on: aTransport limits: limits [

	^ self basicNew initializeTransport: aTransport limits: limits
]

{ #category : 'accessing' }
H2Connection class >> preface [
	"The first bytes of a client (RFC 9113, 3.4)."

	^ #[ 80 82 73 32 42 32 72 84 84 80 47 50 46 48 13 10 13 10 83 77 13 10 13 10 ]
]

{ #category : 'accessing' }
H2Connection class >> recentFramesCount [

	^ 50
]

{ #category : 'accessing' }
H2Connection class >> sideName [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
H2Connection class >> windowUpdatesPerFrame [
	"So many WINDOW_UPDATE frames can come for each DATA frame that I send, and for each stream. A side that reads what it gets needs one or two."

	^ 10
]

{ #category : 'frames' }
H2Connection >> allowPing [
	"Some programs send a PING when DATA has come, to measure how much is on its way: the time until my answer tells how fast the network is. On a fast network that is thousands of them each second."

	pingsLeft := pingsLeft + 1 min: self class maximumPingsLeft
]

{ #category : 'windows' }
H2Connection >> allowWindowUpdates [

	windowUpdatesLeft := windowUpdatesLeft + self class windowUpdatesPerFrame
]

{ #category : 'ending' }
H2Connection >> breakBecause: aFailure [
	"Nothing can be sent any more, or nobody would understand it."

	self endBecause: aFailure saying: [ ]
]

{ #category : 'ending' }
H2Connection >> breakWith: aString [
	"The network is gone."

	self breakBecause: (H2StreamEnded code: H2ErrorCode cancel text: aString)
]

{ #category : 'frames' }
H2Connection >> changeSetting: aNumber to: aValue [

	remoteSettings at: aNumber put: aValue.
	aNumber = H2Settings headerTableSize ifTrue: [ encoder maximumTableSize: aValue ]
]

{ #category : 'times' }
H2Connection >> checkFrame [

	(self is: reader startedAt olderThan: limits transferSeconds) ifTrue: [
		self endWithCode: H2ErrorCode protocolError text: 'The rest of a frame does not come' ]
]

{ #category : 'times' }
H2Connection >> checkHandshake [

	(isEstablished not and: [ self is: openedAt olderThan: limits handshakeSeconds ]) ifTrue: [
		self endWithCode: H2ErrorCode settingsTimeout text: 'No SETTINGS came' ]
]

{ #category : 'times' }
H2Connection >> checkIdle [

	(streams isEmpty and: [ self is: streamsAt olderThan: limits idleSeconds ]) ifTrue: [
		self endWithCode: H2ErrorCode noError text: 'Nothing was asked for some time' ]
]

{ #category : 'streams' }
H2Connection >> checkIgnored: streamId [
	"What came after both sides were done is a mistake. When this side has reset the stream, the other one may not have known."

	(closedStreams includes: streamId) & (closedStreams isIgnored: streamId) not ifTrue: [
		H2ConnectionError signalCode: H2ErrorCode streamClosed text: 'A frame came for a stream that is over' ]
]

{ #category : 'times' }
H2Connection >> checkPeer [
	"Asks the other side whether it is still there."

	pingedAt ifNotNil: [ ^ self checkPingAnswer ].
	(streams isNotEmpty and: [ self is: readAt olderThan: limits keepAliveSeconds ]) ifFalse: [ ^ self ].
	pingedAt := Time millisecondClockValue.
	self send: (H2PingFrame payload: #[ 0 0 0 0 0 0 0 0 ])
]

{ #category : 'writing' }
H2Connection >> checkPieceOf: count from: anInteger [
	"A window that opens by a few bytes at a time would make us send a frame for each of them (CVE-2019-9511)."

	(count < 256 and: [ count < anInteger and: [ smallFrames spend not ] ]) ifTrue: [
		H2ConnectionError enhanceYourCalm: 'The windows are too small' ]
]

{ #category : 'times' }
H2Connection >> checkPingAnswer [
	"What was sent before can still lie in front of the PING. A slow reader that has got much gets the time for that, as long as the network takes more."

	| isLate |
	isLate := sentSinceReceived > H2Frame maximumSize
		          ifTrue: [ self is: (pingedAt max: transport takenAt) olderThan: limits stallSeconds ]
		          ifFalse: [ self is: pingedAt olderThan: limits keepAliveAnswerSeconds ].
	isLate ifTrue: [ self breakWith: 'The other side does not answer any more' ]
]

{ #category : 'times' }
H2Connection >> checkTimes [

	checkedAt := Time millisecondClockValue.
	lock critical: [
			self
				checkHandshake;
				checkFrame;
				checkPeer;
				checkIdle.
			streams values do: [ :each | each checkTimes ] ]
]

{ #category : 'private' }
H2Connection >> closeTransport [
	"Two sides that end at the same moment would wait for each other, so the one that knows that the other side leaves does not wait long."

	isPeerLeaving
		ifTrue: [ transport closeSoon ]
		ifFalse: [ transport close ]
]

{ #category : 'frames' }
H2Connection >> countNuisance [

	nuisances spend ifFalse: [ H2ConnectionError enhanceYourCalm: 'Too many frames that lead to nothing' ]
]

{ #category : 'frames' }
H2Connection >> countPing [
	"One for each DATA frame that I send. The others lead to nothing."

	pingsLeft = 0 ifTrue: [ ^ self countNuisance ].
	pingsLeft := pingsLeft - 1
]

{ #category : 'windows' }
H2Connection >> countWindowUpdate [
	"They are cheap, but without an end they would hold the processor and nothing would be sent any more."

	windowUpdatesLeft = 0 ifTrue: [ ^ self countNuisance ].
	windowUpdatesLeft := windowUpdatesLeft - 1
]

{ #category : 'frames' }
H2Connection >> decode: aFrame [
	"nil when there are too many headers. The table is right even then."

	^ [
		  [ decoder decode: aFrame block ]
			  on: HPACKListTooLarge
			  do: [ nil ] ]
		  on: HPACKError
		  do: [ :error | H2ConnectionError signalCode: H2ErrorCode compressionError text: error messageText ]
]

{ #category : 'ending' }
H2Connection >> drain [
	"Lets the open streams finish, opens no other, and then ends."

	lock critical: [
			isDraining := true.
			self endIfDrained ]
]

{ #category : 'ending' }
H2Connection >> endBecause: aFailure saying: aBlock [

	lock critical: [
			isEnding ifTrue: [ ^ self ].
			isEnding := isDraining := true.
			failure := aFailure.
			self endStreamsBecause: aFailure.
			aBlock value.
			self wakeWriter.
			changed signalAll ].
	transport wakeReader
]

{ #category : 'running' }
H2Connection >> endForInternalError: anError [
	"A mistake of this library. The other side does not learn more. The Transcript gets the place but not the description, in which there can be a header."

	self endWithCode: H2ErrorCode internalError text: 'Internal error'.
	Transcript
		show: ('HTTP/2 connection ended, {1} in {2}' format: {
						 anError class name.
						 anError signalerContext method });
		cr
]

{ #category : 'ending' }
H2Connection >> endIfDrained [

	(isDraining and: [ streams isEmpty ]) ifTrue: [ self endWithCode: H2ErrorCode noError text: '' ]
]

{ #category : 'streams' }
H2Connection >> endStream: streamId because: aStreamError [
	"The other side has done something wrong on this stream."

	self countNuisance.
	streams
		at: streamId
		ifPresent: [ :stream | ^ self reset: stream because: (H2StreamEnded code: aStreamError code text: aStreamError messageText) ].
	closedStreams remember: streamId window: self initialReceiveWindow.
	self send: (H2ResetFrame streamId: streamId code: aStreamError code)
]

{ #category : 'streams' }
H2Connection >> endStreamsBecause: aFailure [

	streams values do: [ :each | each failWith: aFailure ].
	streams removeAll.
	readyStreams removeAll.
	waitingStreams removeAll
]

{ #category : 'ending' }
H2Connection >> endWithCode: aCode text: aString [
	"The other side gets the reason in a last GOAWAY."

	self
		endBecause: (H2StreamEnded code: aCode text: aString)
		saying: [ self send: (H2GoAwayFrame lastStreamId: lastRemoteStreamId code: aCode text: aString) ]
]

{ #category : 'accessing' }
H2Connection >> failure [
	"Why I ended, an H2StreamEnded. nil as long as I go on."

	^ failure
]

{ #category : 'writing' }
H2Connection >> fillBuffer [
	"Waits until there is something to write. Answers false when nothing more comes."

	[
		lock critical: [
				self
					writeControlFrames;
					writeStreams.
				buffer isEmpty ifFalse: [ ^ true ].
				isEnding ifTrue: [ ^ false ].
				isWriterIdle := true ].
		work wait ] repeat
]

{ #category : 'writing' }
H2Connection >> fillBufferOrEnd [

	^ [ self fillBuffer ]
		  on: H2ConnectionError
		  do: [ :error |
				  error endConnection: self.
				  true ]
]

{ #category : 'running' }
H2Connection >> finish [
	"The last frames get a short time to go out."

	writerDone waitTimeoutMilliseconds: 2000.
	[ self closeTransport ] ensure: [
			lock critical: [
					isEnding ifFalse: [ self endStreamsBecause: (H2StreamEnded code: H2ErrorCode cancel text: 'The connection was closed') ].
					isEnding := isOver := true.
					self wakeWriter.
					changed signalAll ].
			self isOverNow ]
]

{ #category : 'running' }
H2Connection >> fork: aBlock at: aPriority named: aString [

	^ (self newProcess: aBlock at: aPriority named: aString)
		  resume;
		  yourself
]

{ #category : 'windows' }
H2Connection >> giveConnectionCredit [
	"At once, and not when the bodies are read: a stream that nobody reads must not hold up the others. Each stream has a window of its own."

	| credit |
	credit := limits connectionWindow - receiveWindow.
	credit * 2 >= limits connectionWindow ifFalse: [ ^ self ].
	receiveWindow := receiveWindow + credit.
	self send: (H2WindowUpdateFrame streamId: 0 increment: credit)
]

{ #category : 'windows' }
H2Connection >> growSendWindows: anInteger [
	"The windows of the open streams change with INITIAL_WINDOW_SIZE. The window of the connection does not (RFC 9113, 6.9.2)."

	anInteger = 0 ifTrue: [ ^ self ].
	streams do: [ :each |
			each sendWindow + anInteger > H2Settings largestWindowSize ifTrue: [
				H2ConnectionError signalCode: H2ErrorCode flowControlError text: 'INITIAL_WINDOW_SIZE makes a window too large' ].
			each growSendWindow: anInteger ]
]

{ #category : 'windows' }
H2Connection >> initialReceiveWindow [
	"Until the other side has seen my SETTINGS, it can send what RFC 9113 allows without them."

	^ isAcknowledged
		  ifTrue: [ limits streamWindow ]
		  ifFalse: [ limits streamWindow max: H2Settings firstWindowSize ]
]

{ #category : 'initialization' }
H2Connection >> initialize [

	super initialize.
	lock := H2Lock new.
	changed := H2Condition on: lock.
	encoder := HPACKEncoder new.
	remoteSettings := H2Settings new.
	streams := Dictionary new.
	closedStreams := H2ClosedStreams new.
	lastRemoteStreamId := 0.
	sendWindow := receiveWindow := H2Settings firstWindowSize.
	buffer := H2Buffer new.
	controlFrames := OrderedCollection new.
	readyStreams := OrderedCollection new.
	waitingStreams := OrderedCollection new.
	recentFrames := OrderedCollection new.
	self
		initializeState;
		initializeTimes
]

{ #category : 'initialization' }
H2Connection >> initializeState [

	work := Semaphore new.
	writerDone := Semaphore new.
	windowUpdatesLeft := self class windowUpdatesPerFrame.
	pingsLeft := 0.
	isFirstFrame := true.
	isWriterIdle := isEstablished := isAcknowledged := isDraining := isPeerLeaving := isEnding := isOver := false
]

{ #category : 'initialization' }
H2Connection >> initializeTimes [

	number := self class nextNumber.
	sentSinceReceived := 0.
	openedAt := readAt := streamsAt := checkedAt := Time millisecondClockValue
]

{ #category : 'initialization' }
H2Connection >> initializeTransport: aTransport limits: aLimits [

	self initialize.
	transport := aTransport.
	limits := aLimits.
	transport stallBytes: limits stallBytes.
	bodies := H2Progress new
		          least: limits stallBytes;
		          yourself.
	reader := self newReader.
	decoder := HPACKDecoder new
		           maximumListSize: aLimits maximumHeaderListSize;
		           yourself.
	nuisances := H2Allowance size: aLimits nuisances perSecond: aLimits nuisancesPerSecond.
	smallFrames := H2Allowance size: aLimits smallFrames perSecond: aLimits smallFramesPerSecond
]

{ #category : 'times' }
H2Connection >> is: aTime olderThan: seconds [
	"nil says that there is nothing to measure, or no limit."

	^ aTime isNotNil and: [ seconds isNotNil and: [ (Time millisecondsSince: aTime) > (seconds * 1000) ] ]
]

{ #category : 'testing' }
H2Connection >> isDraining [

	^ isDraining
]

{ #category : 'testing' }
H2Connection >> isEnding [

	^ isEnding
]

{ #category : 'testing' }
H2Connection >> isEstablished [
	"Whether the first SETTINGS of the other side have come."

	^ isEstablished
]

{ #category : 'streams' }
H2Connection >> isIdle: anInteger [
	"Whether no stream had this number yet."

	self subclassResponsibility
]

{ #category : 'testing' }
H2Connection >> isOver [
	"Whether the transport is closed and my processes have nothing more to do."

	^ isOver
]

{ #category : 'running' }
H2Connection >> isOverNow [
	"A message for my subclasses, sent once. The lock is free."

	
]

{ #category : 'accessing' }
H2Connection >> limits [

	^ limits
]

{ #category : 'accessing' }
H2Connection >> lock [

	^ lock
]

{ #category : 'accessing' }
H2Connection >> log [

	^ log
]

{ #category : 'accessing' }
H2Connection >> log: aFrameLog [
	"An H2FrameLog that gets each frame, or nil."

	log := aFrameLog.
	unlogged := OrderedCollection new
]

{ #category : 'writing' }
H2Connection >> logSentFrames [
	"A log can be slow, so the lock is free."

	| frames |
	log ifNil: [ ^ self ].
	frames := unlogged.
	unlogged := OrderedCollection new.
	frames do: [ :each | log connection: self sent: each ]
]

{ #category : 'accessing' }
H2Connection >> milliseconds [
	"How long ago I began."

	^ Time millisecondsSince: openedAt
]

{ #category : 'accessing' }
H2Connection >> name [
	"Such as client 3."

	^ String streamContents: [ :stream | stream << self class sideName << ' ' << number asString ]
]

{ #category : 'running' }
H2Connection >> newProcess: aBlock at: aPriority named: aString [

	^ aBlock newProcess
		  priority: aPriority;
		  name: 'HTTP/2 ' , aString;
		  yourself
]

{ #category : 'initialization' }
H2Connection >> newReader [

	^ H2FrameReader connection: self transport: transport limits: limits
]

{ #category : 'streams' }
H2Connection >> newStreamFor: streamId [
	"The other side opens a stream. Signals an error when it cannot."

	self subclassResponsibility
]

{ #category : 'private' }
H2Connection >> note: aRecord [

	recentFrames size >= self class recentFramesCount ifTrue: [ recentFrames removeFirst ].
	recentFrames addLast: aRecord
]

{ #category : 'private' }
H2Connection >> noteRefusedType: typeCode flags: flags streamId: streamId size: size [

	lock critical: [
			self note: (H2FrameRecord
					 refusedType: typeCode
					 flags: flags
					 streamId: streamId
					 size: size) ]
]

{ #category : 'private' }
H2Connection >> noteSent: aFrame [

	self note: (H2FrameRecord sent: aFrame).
	log ifNotNil: [ unlogged addLast: aFrame ]
]

{ #category : 'streams' }
H2Connection >> open: aStream as: anInteger [
	"The lock is held."

	self allowWindowUpdates.
	aStream openAs: anInteger.
	streams at: anInteger put: aStream
]

{ #category : 'running' }
H2Connection >> openTransport [
	"Returns when both sides know what they speak."

	[ transport prepare ] whileFalse: [ self waitForInput ]
]

{ #category : 'running' }
H2Connection >> ownSettings [
	"The entries of my SETTINGS frame."

	^ {
		  (H2Settings maximumStreams -> limits maximumStreams).
		  (H2Settings initialWindowSize -> limits streamWindow).
		  (H2Settings maximumHeaderListSize -> limits maximumHeaderListSize) }
]

{ #category : 'running' }
H2Connection >> prepareTransport [
	"When this fails, the process that writes learns it from the transport."

	[ self openTransport ] ensure: [ self startWriter ]
]

{ #category : 'printing' }
H2Connection >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: self stateName;
		nextPutAll: ', ';
		print: streams size;
		nextPutAll: ' streams)'
]

{ #category : 'running' }
H2Connection >> readPreface [
	"What comes before the first frame of the other side."

	
]

{ #category : 'running' }
H2Connection >> receive: aFrame [

	readAt := Time millisecondClockValue.
	pingedAt := nil.
	sentSinceReceived := 0.
	isFirstFrame ifTrue: [
			(aFrame isSettings and: [ aFrame isAcknowledgment not ]) ifFalse: [
				H2ConnectionError protocolError: 'The first frame is not SETTINGS' ].
			isFirstFrame := false ].
	aFrame receivedBy: self
]

{ #category : 'frames' }
H2Connection >> receiveData: aFrame [
	"The bytes count for the window of the connection, whatever becomes of them (RFC 9113, 6.9)."

	| stream |
	aFrame payloadSize > receiveWindow ifTrue: [
		H2ConnectionError signalCode: H2ErrorCode flowControlError text: 'DATA does not fit in the window of the connection' ].
	receiveWindow := receiveWindow - aFrame payloadSize.
	self giveConnectionCredit.
	(aFrame bytes isEmpty and: [ aFrame isEndOfStream not ]) ifTrue: [ self countNuisance ].
	stream := self streamAt: aFrame streamId.
	stream ifNil: [ self receiveLateData: aFrame ] ifNotNil: [ stream receiveData: aFrame ]
]

{ #category : 'frames' }
H2Connection >> receiveGoAway: aFrame [
	"The other side opens no more streams, and accepts none."

	isDraining := isPeerLeaving := true.
	self endIfDrained
]

{ #category : 'frames' }
H2Connection >> receiveHeaders: aFrame [
	"The block is read in any case, for it can change the table of the decoder."

	| stream |
	aFrame headers: (self decode: aFrame).
	stream := (self streamForHeaders: aFrame) ifNil: [ ^ self ].
	aFrame headers ifNil: [ ^ stream receiveLargeHeadersEndStream: aFrame isEndOfStream ].
	aFrame dependsOnItself ifTrue: [ H2StreamError protocolError: 'A stream depends on itself' streamId: aFrame streamId ].
	[ stream receiveHeaders: aFrame headers endStream: aFrame isEndOfStream ]
		on: H2MalformedMessage
		do: [ :error | H2StreamError protocolError: error messageText streamId: aFrame streamId ]
]

{ #category : 'receiving' }
H2Connection >> receiveLateData: aFrame [
	"The stream is over. After our reset, the other side cannot send more than its window had left. The oldest streams are forgotten."

	self checkIgnored: aFrame streamId.
	(closedStreams includes: aFrame streamId) ifFalse: [ ^ self countNuisance ].
	(closedStreams take: aFrame payloadSize from: aFrame streamId) ifFalse: [
		H2ConnectionError signalCode: H2ErrorCode flowControlError text: 'DATA does not fit in the window of a stream that was reset' ]
]

{ #category : 'running' }
H2Connection >> receiveNext [

	| frame |
	[
		frame := reader next.
		lock critical: [
				self note: (H2FrameRecord received: frame).
				self receive: frame ] ]
		on: H2StreamError
		do: [ :error | lock critical: [ self endStream: error streamId because: error ] ].
	frame ifNotNil: [ log ifNotNil: [ log connection: self received: frame ] ].
	(Time millisecondsSince: checkedAt) > self tickWithStreams ifTrue: [ self checkTimes ]
]

{ #category : 'frames' }
H2Connection >> receivePing: aFrame [

	self countPing.
	self send: aFrame asAcknowledgment
]

{ #category : 'frames' }
H2Connection >> receivePingAcknowledgment: aFrame [
	"That something has come is enough."

	
]

{ #category : 'frames' }
H2Connection >> receivePriority: aFrame [
	"RFC 9113, 5.3.2: the priorities mean nothing any more."

	self countNuisance.
	aFrame dependsOnItself ifTrue: [ H2StreamError protocolError: 'A stream depends on itself' streamId: aFrame streamId ]
]

{ #category : 'frames' }
H2Connection >> receiveReset: aFrame [
	"A stream that is opened and reset at once costs us more than the other side (CVE-2023-44487)."

	self countNuisance.
	(self streamAt: aFrame streamId) ifNotNil: [ :stream | stream receiveReset: aFrame ]
]

{ #category : 'frames' }
H2Connection >> receiveSettings: aFrame [
	"The open streams are visited once for each frame, and not for each of its entries (CVE-2020-11080)."

	| before |
	self countNuisance.
	aFrame entries size > limits maximumSettings ifTrue: [ H2ConnectionError enhanceYourCalm: 'Too many entries in SETTINGS' ].
	before := remoteSettings initialWindowSize.
	aFrame entries do: [ :each | self changeSetting: each key to: each value ].
	self growSendWindows: remoteSettings initialWindowSize - before.
	self send: H2SettingsFrame acknowledgment.
	isEstablished := true.
	changed signalAll
]

{ #category : 'frames' }
H2Connection >> receiveSettingsAcknowledgment [
	"From now on the other side knows my windows."

	| growth |
	isAcknowledged ifTrue: [ ^ self countNuisance ].
	growth := self initialReceiveWindow negated.
	isAcknowledged := true.
	growth := growth + self initialReceiveWindow.
	streams do: [ :each | each growReceiveWindow: growth ].
	closedStreams growWindows: growth
]

{ #category : 'frames' }
H2Connection >> receiveUnknown: aFrame [
	"RFC 9113, 4.1"

	self countNuisance
]

{ #category : 'accessing' }
H2Connection >> receiveWindow [

	^ receiveWindow
]

{ #category : 'frames' }
H2Connection >> receiveWindowUpdate: aFrame [

	self countWindowUpdate.
	aFrame streamId = 0 ifFalse: [ ^ (self streamAt: aFrame streamId) ifNotNil: [ :stream | stream receiveWindowUpdate: aFrame ] ].
	aFrame increment = 0 ifTrue: [ H2ConnectionError protocolError: 'WINDOW_UPDATE without an increment' ].
	sendWindow + aFrame increment > H2Settings largestWindowSize ifTrue: [
		H2ConnectionError signalCode: H2ErrorCode flowControlError text: 'The window of the connection is too large' ].
	sendWindow := sendWindow + aFrame increment.
	self wakeWaitingStreams
]

{ #category : 'accessing' }
H2Connection >> recentFrames [
	"The last frames in both directions, the oldest first: H2FrameRecords."

	^ lock critical: [ recentFrames asArray ]
]

{ #category : 'accessing' }
H2Connection >> remoteSettings [
	"What the other side has said about itself."

	^ remoteSettings
]

{ #category : 'streams' }
H2Connection >> reset: aStream because: aFailure [
	"The lock is held."

	aStream failWith: aFailure.
	aStream isOpened ifTrue: [ self send: (H2ResetFrame streamId: aStream id code: aFailure code) ].
	self streamIsOver: aStream ignoring: true
]

{ #category : 'running' }
H2Connection >> run [
	"Reads until I end."

	[
		[
			[
				self prepareTransport.
				self readPreface.
				[ isEnding ] whileFalse: [ self receiveNext ] ]
				on: H2ConnectionOver , H2ConnectionError , H2TransportError
				do: [ :error | error endConnection: self ] ]
			on: Error
			do: [ :error | self endForInternalError: error ] ] ensure: [ self finish ]
]

{ #category : 'writing' }
H2Connection >> send: aFrame [
	"What concerns the connection goes before the bodies. The lock is held."

	controlFrames addLast: aFrame.
	self wakeWriter
]

{ #category : 'accessing' }
H2Connection >> sendWindow [
	"How many bytes of all bodies the other side accepts now."

	^ sendWindow
]

{ #category : 'running' }
H2Connection >> startAt: aPriority [
	"Forks my two processes. The one that writes starts when the transport is ready."

	lock critical: [
			self writePreface.
			self send: (H2SettingsFrame entries: self ownSettings).
			self giveConnectionCredit ].
	writerProcess := self newProcess: [ self writeAll ] at: aPriority named: 'writer'.
	readerProcess := self fork: [ self run ] at: aPriority named: 'reader'
]

{ #category : 'running' }
H2Connection >> startWriter [

	writerProcess resume
]

{ #category : 'accessing' }
H2Connection >> stateName [

	isOver ifTrue: [ ^ 'closed' ].
	isEnding ifTrue: [ ^ 'closing' ].
	isDraining ifTrue: [ ^ 'draining' ].
	^ isEstablished
		  ifTrue: [ 'open' ]
		  ifFalse: [ 'connecting' ]
]

{ #category : 'ending' }
H2Connection >> stop [
	"Ends at once. The open streams fail."

	self endWithCode: H2ErrorCode noError text: 'This side has closed the connection'
]

{ #category : 'streams' }
H2Connection >> streamAt: anInteger [
	"nil when the stream is over. Signals H2ConnectionError when it was never opened (RFC 9113, 5.1)."

	^ streams at: anInteger ifAbsent: [
			  (self isIdle: anInteger) ifTrue: [ H2ConnectionError protocolError: 'A frame came for a stream that is not open' ].
			  nil ]
]

{ #category : 'streams' }
H2Connection >> streamCanWrite: aStream [
	"Gives the stream a turn to write, when it needs one and does not wait for one already. The lock is held."

	(aStream isQueued or: [ aStream canWrite not ]) ifTrue: [ ^ self ].
	aStream isQueued: true.
	(aStream needsConnectionWindow and: [ sendWindow <= 0 ]) ifTrue: [ ^ waitingStreams addLast: aStream ].
	readyStreams addLast: aStream.
	self wakeWriter
]

{ #category : 'streams' }
H2Connection >> streamForHeaders: aFrame [
	"The open stream, or a new one. nil when the frame is to be ignored."

	^ streams at: aFrame streamId ifAbsent: [
			  (closedStreams includes: aFrame streamId) ifTrue: [
					  self
						  checkIgnored: aFrame streamId;
						  countNuisance.
					  ^ nil ].
			  self newStreamFor: aFrame streamId ]
]

{ #category : 'streams' }
H2Connection >> streamIsOver: aStream ignoring: aBoolean [
	"The lock is held. With true, frames that the other side has sent before it knew are ignored."

	streams removeKey: aStream id ifAbsent: [ ^ self ].
	waitingStreams remove: aStream ifAbsent: [ ].
	closedStreams remember: aStream id window: (aBoolean ifTrue: [ aStream receiveWindow ]).
	streamsAt := Time millisecondClockValue.
	self endIfDrained
]

{ #category : 'accessing' }
H2Connection >> streams [
	"The streams that are open now, in the order of their numbers."

	^ lock critical: [ streams values sorted: [ :one :other | one id <= other id ] ]
]

{ #category : 'times' }
H2Connection >> takenAt [
	"When the other side took enough of all bodies for the last time. While my window is closed, what the network does says nothing about them."

	^ sendWindow > 0
		  ifTrue: [ bodies at max: transport takenAt ]
		  ifFalse: [ bodies at ]
]

{ #category : 'running' }
H2Connection >> tick [
	"How long I wait for input before I look at the times again."

	^ streams isEmpty
		  ifTrue: [ self tickWithoutStreams ]
		  ifFalse: [ self tickWithStreams ]
]

{ #category : 'running' }
H2Connection >> tickWithStreams [
	"How often I look at the times, in milliseconds."

	^ 50
]

{ #category : 'running' }
H2Connection >> tickWithoutStreams [

	^ 500
]

{ #category : 'accessing' }
H2Connection >> transport [

	^ transport
]

{ #category : 'running' }
H2Connection >> waitForInput [
	"The process that reads has nothing to read."

	self checkTimes.
	isEnding ifTrue: [ H2ConnectionOver signal ].
	transport waitForInput: self tick
]

{ #category : 'ending' }
H2Connection >> waitUntilOver: milliseconds [
	"Answers whether I am over after this time."

	^ changed
		  when: [ isOver ]
		  do: [ true ]
		  within: milliseconds
		  ifTimedOut: [ false ]
]

{ #category : 'windows' }
H2Connection >> wakeWaitingStreams [

	| waiting |
	waiting := waitingStreams.
	waitingStreams := OrderedCollection new.
	waiting do: [ :each |
			each isQueued: false.
			self streamCanWrite: each ]
]

{ #category : 'writing' }
H2Connection >> wakeWriter [

	isWriterIdle ifFalse: [ ^ self ].
	isWriterIdle := false.
	work signal
]

{ #category : 'writing' }
H2Connection >> writeAll [
	"Ends when nothing more is to be written, or can be."

	[
		[ [ self writeBatch ] whileTrue ]
			on: H2TransportError
			do: [ :error | error endConnection: self ] ] ensure: [ writerDone signal ]
]

{ #category : 'writing' }
H2Connection >> writeBatch [
	"Answers false when nothing more is to be written. A mistake of the other side still has to be told."

	self fillBufferOrEnd ifFalse: [ ^ false ].
	self logSentFrames.
	sentSinceReceived := sentSinceReceived + buffer size.
	transport send: buffer bytes count: buffer size within: limits stallSeconds.
	buffer removeAll.
	^ true
]

{ #category : 'writing' }
H2Connection >> writeControlFrames [

	[ controlFrames isNotEmpty ] whileTrue: [ self writeFrame: controlFrames removeFirst ]
]

{ #category : 'writing' }
H2Connection >> writeData: aByteArray of: aStream endStream: aBoolean [

	self
		allowWindowUpdates;
		allowPing.
	sendWindow := sendWindow - aByteArray size.
	bodies add: aByteArray size.
	self writeFrame: (H2DataFrame streamId: aStream id bytes: aByteArray endStream: aBoolean)
]

{ #category : 'writing' }
H2Connection >> writeFrame: aFrame [

	aFrame writeOn: buffer.
	self noteSent: aFrame
]

{ #category : 'writing' }
H2Connection >> writeHeaders: headers of: aStream endStream: aBoolean [

	| frame |
	frame := H2HeadersFrame streamId: aStream id block: (encoder encode: headers) endStream: aBoolean.
	frame headers: headers.
	self writeFrame: frame
]

{ #category : 'running' }
H2Connection >> writePreface [
	"What comes before my first frame."

	
]

{ #category : 'writing' }
H2Connection >> writeStreams [
	"Each stream that can write gets a turn, and then waits behind the others."

	[ readyStreams isNotEmpty and: [ buffer size < self class batchSize ] ] whileTrue: [
			| stream |
			stream := readyStreams removeFirst.
			stream isQueued: false.
			stream isClosed ifFalse: [
					stream write.
					self streamCanWrite: stream ] ]
]
