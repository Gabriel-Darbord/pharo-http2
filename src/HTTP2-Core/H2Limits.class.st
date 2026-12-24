"
I say how much one connection may ask of this image. The other side is a stranger, so each of my values has a default, and reaching one ends a stream or the connection.

	H2Limits new
		maximumStreams: 10;
		maximumHeaderListSize: 16384;
		yourself

What the other side can fill:
- maximumStreams: how many streams it can have open at the same time;
- maximumHeaderListSize: the bytes of the headers of one message, 32 more counted for each header;
- maximumContinuations: how many CONTINUATION frames one block of headers can have;
- maximumSettings: how many entries one SETTINGS frame can have;
- streamWindow: the bytes of a body that wait for their reader, for each stream. The bodies of one connection never fill more than maximumStreams times this;
- connectionWindow: the bytes of all bodies that can be on their way at the same time;
- sendBufferSize: the bytes of a body that wait to be sent, for each stream. Who writes more waits.

What it can do now and then, but not all the time:
- nuisances: frames that cost us more than the other side, such as a stream that is opened and reset at once, an empty DATA frame, a PING, or a WINDOW_UPDATE when nothing was sent. So many can come at once, and nuisancesPerSecond more in each second;
- smallFrames: how often a tiny window can make us cut a body into a tiny frame, with smallFramesPerSecond.

How long it can take:
- handshakeSeconds: until its first SETTINGS frame has come, with the TLS handshake before it;
- transferSeconds: for the rest of a frame that has started;
- stallSeconds: how long it can take too little of a body that waits to be sent, because a window is closed or because the network has no room. The system keeps hundreds of kilobytes for a reader that is slow, and then takes nothing until half of them are read. So a short time here also ends readers that never stop reading;
- stallBytes: how much is enough in that time, when so much waits. One byte is enough here, for a client chose its server. H2ServerLimits asks for more;
- keepAliveSeconds: how long it can be quiet before a PING asks whether it is still there, and keepAliveAnswerSeconds for the answer;
- idleSeconds: how long a connection without streams stays open.
"
Class {
	#name : 'H2Limits',
	#superclass : 'Object',
	#instVars : [
		'maximumStreams',
		'maximumHeaderListSize',
		'maximumContinuations',
		'streamWindow',
		'connectionWindow',
		'sendBufferSize',
		'nuisances',
		'nuisancesPerSecond',
		'smallFrames',
		'smallFramesPerSecond',
		'handshakeSeconds',
		'transferSeconds',
		'stallSeconds',
		'keepAliveSeconds',
		'keepAliveAnswerSeconds',
		'idleSeconds',
		'maximumSettings',
		'stallBytes'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
H2Limits >> connectionWindow [

	^ connectionWindow
]

{ #category : 'accessing' }
H2Limits >> connectionWindow: aNumber [

	connectionWindow := aNumber
]

{ #category : 'accessing' }
H2Limits >> handshakeSeconds [

	^ handshakeSeconds
]

{ #category : 'accessing' }
H2Limits >> handshakeSeconds: aNumber [

	handshakeSeconds := aNumber
]

{ #category : 'accessing' }
H2Limits >> idleSeconds [

	^ idleSeconds
]

{ #category : 'accessing' }
H2Limits >> idleSeconds: aNumber [

	idleSeconds := aNumber
]

{ #category : 'initialization' }
H2Limits >> initialize [

	super initialize.
	self
		initializeSizes;
		initializeAllowances;
		initializeTimes
]

{ #category : 'initialization' }
H2Limits >> initializeAllowances [

	nuisances := 1000.
	nuisancesPerSecond := 100.
	smallFrames := 10000.
	smallFramesPerSecond := 1000
]

{ #category : 'initialization' }
H2Limits >> initializeSizes [

	maximumStreams := 100.
	maximumHeaderListSize := 65536.
	maximumContinuations := 64.
	maximumSettings := 32.
	streamWindow := 262144.
	connectionWindow := 1048576.
	sendBufferSize := 65536
]

{ #category : 'initialization' }
H2Limits >> initializeTimes [

	handshakeSeconds := 10.
	transferSeconds := 20.
	stallSeconds := 120.
	stallBytes := 1.
	keepAliveSeconds := 60.
	keepAliveAnswerSeconds := 20.
	idleSeconds := 300
]

{ #category : 'accessing' }
H2Limits >> keepAliveAnswerSeconds [

	^ keepAliveAnswerSeconds
]

{ #category : 'accessing' }
H2Limits >> keepAliveAnswerSeconds: aNumber [

	keepAliveAnswerSeconds := aNumber
]

{ #category : 'accessing' }
H2Limits >> keepAliveSeconds [

	^ keepAliveSeconds
]

{ #category : 'accessing' }
H2Limits >> keepAliveSeconds: aNumber [

	keepAliveSeconds := aNumber
]

{ #category : 'accessing' }
H2Limits >> maximumContinuations [

	^ maximumContinuations
]

{ #category : 'accessing' }
H2Limits >> maximumContinuations: aNumber [

	maximumContinuations := aNumber
]

{ #category : 'accessing' }
H2Limits >> maximumHeaderListSize [

	^ maximumHeaderListSize
]

{ #category : 'accessing' }
H2Limits >> maximumHeaderListSize: aNumber [

	maximumHeaderListSize := aNumber
]

{ #category : 'accessing' }
H2Limits >> maximumSettings [

	^ maximumSettings
]

{ #category : 'accessing' }
H2Limits >> maximumSettings: aNumber [

	maximumSettings := aNumber
]

{ #category : 'accessing' }
H2Limits >> maximumStreams [

	^ maximumStreams
]

{ #category : 'accessing' }
H2Limits >> maximumStreams: aNumber [

	maximumStreams := aNumber
]

{ #category : 'accessing' }
H2Limits >> nuisances [

	^ nuisances
]

{ #category : 'accessing' }
H2Limits >> nuisances: aNumber [

	nuisances := aNumber
]

{ #category : 'accessing' }
H2Limits >> nuisancesPerSecond [

	^ nuisancesPerSecond
]

{ #category : 'accessing' }
H2Limits >> nuisancesPerSecond: aNumber [

	nuisancesPerSecond := aNumber
]

{ #category : 'accessing' }
H2Limits >> sendBufferSize [

	^ sendBufferSize
]

{ #category : 'accessing' }
H2Limits >> sendBufferSize: aNumber [

	sendBufferSize := aNumber
]

{ #category : 'accessing' }
H2Limits >> smallFrames [

	^ smallFrames
]

{ #category : 'accessing' }
H2Limits >> smallFrames: aNumber [

	smallFrames := aNumber
]

{ #category : 'accessing' }
H2Limits >> smallFramesPerSecond [

	^ smallFramesPerSecond
]

{ #category : 'accessing' }
H2Limits >> smallFramesPerSecond: aNumber [

	smallFramesPerSecond := aNumber
]

{ #category : 'accessing' }
H2Limits >> stallBytes [

	^ stallBytes
]

{ #category : 'accessing' }
H2Limits >> stallBytes: aNumber [

	stallBytes := aNumber
]

{ #category : 'accessing' }
H2Limits >> stallSeconds [

	^ stallSeconds
]

{ #category : 'accessing' }
H2Limits >> stallSeconds: aNumber [

	stallSeconds := aNumber
]

{ #category : 'accessing' }
H2Limits >> streamWindow [

	^ streamWindow
]

{ #category : 'accessing' }
H2Limits >> streamWindow: aNumber [

	streamWindow := aNumber
]

{ #category : 'accessing' }
H2Limits >> transferSeconds [

	^ transferSeconds
]

{ #category : 'accessing' }
H2Limits >> transferSeconds: aNumber [

	transferSeconds := aNumber
]
