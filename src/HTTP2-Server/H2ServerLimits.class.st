"
I add to the limits of one connection those of a whole H2Server. They hold for HTTP/1.1 too, where the end of the connection or a status such as 503 says what HTTP/2 says with an error.

- maximumConnections: a connection above this number is closed at once.
- maximumBodyBytes: how many bytes the bodies of all requests may hold together. A request that does not fit any more is refused with REFUSED_STREAM, which says that it can be sent again later.
- maximumConnectionBodyBytes: how many of them can belong to one connection, a quarter unless you say more. A larger body never fits, so it gets 413.
- stallBytes: a client has to take so many bytes of the answers in each stallSeconds, or all that waits. It has to send as many of a body that the server keeps whole. Else a client could make me hold much memory for one byte now and then.
- stopSeconds: how long the running requests have to finish when the server stops.

	(H2Server on: 8080) limits
		maximumConnections: 50;
		maximumStreams: 20
"
Class {
	#name : 'H2ServerLimits',
	#superclass : 'H2Limits',
	#instVars : [
		'maximumConnections',
		'maximumBodyBytes',
		'stopSeconds',
		'maximumConnectionBodyBytes'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'initialization' }
H2ServerLimits >> initializeSizes [

	super initializeSizes.
	maximumConnections := 256.
	maximumBodyBytes := 268435456
]

{ #category : 'initialization' }
H2ServerLimits >> initializeTimes [

	super initializeTimes.
	stallBytes := 16384.
	stopSeconds := 10
]

{ #category : 'accessing' }
H2ServerLimits >> maximumBodyBytes [

	^ maximumBodyBytes
]

{ #category : 'accessing' }
H2ServerLimits >> maximumBodyBytes: anInteger [
	"Counts at once, also for a server that runs."

	maximumBodyBytes := anInteger
]

{ #category : 'accessing' }
H2ServerLimits >> maximumConnectionBodyBytes [
	"A quarter of all, so that one stranger cannot take the room of the others."

	^ maximumConnectionBodyBytes ifNil: [ maximumBodyBytes // 4 ]
]

{ #category : 'accessing' }
H2ServerLimits >> maximumConnectionBodyBytes: anInteger [
	"Counts at once, also for a server that runs. nil for a quarter of #maximumBodyBytes."

	maximumConnectionBodyBytes := anInteger
]

{ #category : 'accessing' }
H2ServerLimits >> maximumConnections [

	^ maximumConnections
]

{ #category : 'accessing' }
H2ServerLimits >> maximumConnections: anInteger [

	maximumConnections := anInteger
]

{ #category : 'accessing' }
H2ServerLimits >> stopSeconds [

	^ stopSeconds
]

{ #category : 'accessing' }
H2ServerLimits >> stopSeconds: aNumber [

	stopSeconds := aNumber
]
