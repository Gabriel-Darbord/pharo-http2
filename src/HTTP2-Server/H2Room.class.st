"
I am the room that the body of one request takes in the memory of a server. Two H2Budgets count it: the one of its connection, and the one of all connections together.

	room := H2Room ofConnection: H2Budget new ofServer: H2Budget new limits: H2ServerLimits new.
	room promise: 1000. ""true""
	room bodyHasSize: 200.
	room giveBack

A client says how long its body will be before it sends it. This promise costs the client nothing, so it only takes room from its own connection. The others lose room only for the bytes that have come.

- promised: what I have taken from my connection;
- taken: what I have taken from the server;
- keepsBody: the server keeps the whole body. When the handler reads it as a stream, only the bytes that wait for the handler are in memory;
- isReleased: the request is over, and I do not grow any more;
- mutex: what comes can still grow me while the handler ends.
"
Class {
	#name : 'H2Room',
	#superclass : 'Object',
	#instVars : [
		'ofConnection',
		'ofServer',
		'limits',
		'promised',
		'taken',
		'keepsBody',
		'isReleased',
		'mutex'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'instance creation' }
H2Room class >> ofConnection: anH2Budget ofServer: anotherH2Budget limits: anH2ServerLimits [

	^ self basicNew
		  initializeOfConnection: anH2Budget ofServer: anotherH2Budget limits: anH2ServerLimits;
		  yourself
]

{ #category : 'taking' }
H2Room >> bodyHasSize: count [
	"So many bytes have come and were read. Signals ZnEntityTooLarge when they can never fit, and H2NoRoom when the others hold too much."

	keepsBody ifTrue: [ self growTo: count ]
]

{ #category : 'taking' }
H2Room >> giveBack [
	"The request is over."

	mutex critical: [
			isReleased := true.
			ofConnection giveBack: promised.
			ofServer giveBack: taken.
			promised := taken := 0 ]
]

{ #category : 'private' }
H2Room >> growPromiseTo: size [

	size <= promised ifTrue: [ ^ self ].
	(ofConnection take: size - promised within: limits maximumConnectionBodyBytes) ifFalse: [ H2NoRoom signal ].
	promised := size
]

{ #category : 'private' }
H2Room >> growTo: size [

	size > limits maximumConnectionBodyBytes ifTrue: [ ZnEntityTooLarge signal ].
	mutex critical: [
			(isReleased or: [ size <= taken ]) ifTrue: [ ^ self ].
			self growPromiseTo: size.
			(ofServer take: size - taken within: limits maximumBodyBytes) ifFalse: [ H2NoRoom signal ].
			taken := size ]
]

{ #category : 'initialization' }
H2Room >> initializeOfConnection: anH2Budget ofServer: anotherH2Budget limits: anH2ServerLimits [

	self initialize.
	ofConnection := anH2Budget.
	ofServer := anotherH2Budget.
	limits := anH2ServerLimits.
	mutex := H2Lock new.
	promised := taken := 0.
	keepsBody := true.
	isReleased := false
]

{ #category : 'accessing' }
H2Room >> keepsBody [

	^ keepsBody
]

{ #category : 'accessing' }
H2Room >> keepsBody: aBoolean [

	keepsBody := aBoolean
]

{ #category : 'taking' }
H2Room >> promise: count [
	"So many bytes will come. Answers whether there is room for them now."

	((ofServer hasRoomFor: count within: limits maximumBodyBytes) and: [
		 ofConnection take: count within: limits maximumConnectionBodyBytes ]) ifFalse: [ ^ false ].
	promised := count.
	^ true
]

{ #category : 'taking' }
H2Room >> unreadBytesAre: count [
	"So many bytes wait for the handler. Signals the same errors."

	keepsBody ifFalse: [ self growTo: count ]
]
