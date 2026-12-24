"
I add to the limits of one connection those of a whole H2Server.

- maximumConnections: a connection above this number is closed at once.
- maximumBodyBytes: how many bytes the bodies of all requests may hold together. A request that does not fit any more is refused with REFUSED_STREAM, which says that it can be sent again later.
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
		'stopSeconds'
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
