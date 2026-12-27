"
I am a stream seen by the client: I send a request, and get its answer.

	stream := connection newStream.
	stream sendHeaders: request headers endStream: true.
	stream answer status

- answer: the H2ResponseHeaders. The interim answers before them, those from 100 to 199, are dropped;
- isBodyless: the request was HEAD, so that a content-length says nothing about my body;
- isAnnounced: my connection knows that I have headers to send;
- isHeld: I gathered when I got my headers, so they stay with me until I stop gathering;
- exchange: the H2Exchange that I carry, or nil.
"
Class {
	#name : 'H2ClientStream',
	#superclass : 'H2Stream',
	#instVars : [
		'answer',
		'isBodyless',
		'exchange',
		'isAnnounced',
		'isHeld'
	],
	#category : 'HTTP2-Client-Requests',
	#package : 'HTTP2-Client',
	#tag : 'Requests'
}

{ #category : 'private' }
H2ClientStream >> announce [
	"The numbers of the streams follow the order in which their headers leave. While I gather, others can go before me, so I take none. My connection knows me even so, for it looks at my times and tells me when it ends."

	isAnnounced ifTrue: [ ^ self ].
	isAnnounced := true.
	isHeld := isGathering.
	connection streamHasHeaders: self
]

{ #category : 'receiving' }
H2ClientStream >> answer [
	"The H2ResponseHeaders. Waits for them, and signals H2StreamEnded when they do not come."

	^ self whenReceived: [ answer isNotNil ] do: [ answer ]
]

{ #category : 'accessing' }
H2ClientStream >> beBodyless [
	"The request is HEAD."

	isBodyless := true
]

{ #category : 'frames' }
H2ClientStream >> canWrite [
	"Once I have a number, my headers must leave before those of the next stream, even when I gather what comes after them."

	^ (id isNotNil and: [ self isClosed not and: [ pendingHeaders isNotEmpty ] ]) or: [ super canWrite ]
]

{ #category : 'frames' }
H2ClientStream >> checkDataAllowed [

	answer ifNil: [ H2StreamError protocolError: 'A body came before its headers' streamId: id ]
]

{ #category : 'private' }
H2ClientStream >> countReceived: anInteger [

	super countReceived: anInteger.
	connection noteService
]

{ #category : 'accessing' }
H2ClientStream >> exchange [
	"The H2Exchange that I carry, or nil."

	^ exchange
]

{ #category : 'accessing' }
H2ClientStream >> exchange: anH2Exchange [

	exchange := anH2Exchange
]

{ #category : 'frames' }
H2ClientStream >> failWith: aFailure [
	"The server has surely done nothing with a request that it did not get."

	super failWith: (isOpened
			 ifTrue: [ aFailure ]
			 ifFalse: [ aFailure asUnprocessed ])
]

{ #category : 'testing' }
H2ClientStream >> hasAnswer [

	^ answer isNotNil
]

{ #category : 'initialization' }
H2ClientStream >> initialize [

	super initialize.
	isBodyless := isAnnounced := isHeld := false
]

{ #category : 'testing' }
H2ClientStream >> isHeld [
	"Whether my headers wait until I stop gathering."

	^ isHeld
]

{ #category : 'frames' }
H2ClientStream >> receiveHeaders: headers endStream: aBoolean [

	| list |
	answer ifNotNil: [ ^ self receiveTrailers: headers endStream: aBoolean ].
	list := H2ResponseHeaders from: headers.
	self countReceived: 1.
	list isInterim ifTrue: [ ^ self receiveInterimEndingStream: aBoolean ].
	answer := list.
	expectedSize := self sizeIn: list.
	connection countAnswer.
	changed signalAll.
	aBoolean ifTrue: [ self endRemote ]
]

{ #category : 'frames' }
H2ClientStream >> receiveInterimEndingStream: aBoolean [

	aBoolean ifTrue: [ H2StreamError protocolError: 'An answer with a status below 200 cannot be the last' streamId: id ].
	connection countNuisance
]

{ #category : 'sending' }
H2ClientStream >> sendHeaders: headers endStream: aBoolean [

	super sendHeaders: headers endStream: aBoolean.
	self announce
]

{ #category : 'frames' }
H2ClientStream >> sizeIn: aHeaderList [
	"These answers have no body, whatever they say (RFC 9110, 6.4.1)."

	^ (isBodyless or: [ #( 204 304 ) includes: aHeaderList status ])
		  ifTrue: [ 0 ]
		  ifFalse: [ aHeaderList contentLength ]
]

{ #category : 'private' }
H2ClientStream >> stopGathering [
	"The server could not do anything for me until now."

	super stopGathering.
	isHeld ifFalse: [ ^ self ].
	isHeld := false.
	received restart.
	connection streamIsGathered: self
]

{ #category : 'receiving' }
H2ClientStream >> stopReading [

	self cancel
]

{ #category : 'frames' }
H2ClientStream >> waitingSince [
	"Without a number I wait for a place. As long as the server works for the others, it can still give me one. While my headers are held, only somebody who reads waits."

	id ifNotNil: [ ^ super waitingSince ].
	isHeld ifTrue: [ ^ isReading ifTrue: [ received at ] ].
	^ received at max: connection servedAt
]
