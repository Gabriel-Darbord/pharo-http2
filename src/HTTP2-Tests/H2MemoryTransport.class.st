"
I am one end of a connection that stays in the image, so that a test needs no network.

	| ends |
	ends := H2MemoryTransport pair.
	ends first send: #[ 1 2 3 ] count: 3 within: 1.
	ends second receiveInto: (ByteArray new: 10) startingAt: 1

With a capacity I take only so many bytes that nobody has read, as a network does.
"
Class {
	#name : 'H2MemoryTransport',
	#superclass : 'H2Transport',
	#instVars : [
		'queue',
		'capacity',
		'mutex',
		'arrived',
		'room',
		'peer',
		'isOpen'
	],
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'instance creation' }
H2MemoryTransport class >> pair [
	"The two ends."

	| one other |
	one := self new.
	other := self new.
	one peer: other.
	other peer: one.
	^ {
		  one.
		  other }
]

{ #category : 'accessing' }
H2MemoryTransport >> capacity: anInteger [
	"How many bytes can wait here for the one that reads from me."

	capacity := anInteger
]

{ #category : 'closing' }
H2MemoryTransport >> close [

	self destroy
]

{ #category : 'accessing' }
H2MemoryTransport >> description [

	^ 'memory'
]

{ #category : 'closing' }
H2MemoryTransport >> destroy [

	isOpen := false.
	self wakeAll.
	peer wakeAll
]

{ #category : 'initialization' }
H2MemoryTransport >> initialize [

	super initialize.
	queue := H2ByteQueue new.
	mutex := Mutex new.
	arrived := Semaphore new.
	room := Semaphore new.
	capacity := SmallInteger maxVal.
	isOpen := true
]

{ #category : 'testing' }
H2MemoryTransport >> isLeft [

	^ isOpen not
]

{ #category : 'testing' }
H2MemoryTransport >> isOpen [
	"What has come before the end can still be read."

	^ isOpen and: [ queue isNotEmpty or: [ peer isLeft not ] ]
]

{ #category : 'accessing' }
H2MemoryTransport >> peer: aTransport [

	peer := aTransport
]

{ #category : 'receiving' }
H2MemoryTransport >> receiveInto: aByteArray startingAt: anInteger [

	^ mutex critical: [
			  | count |
			  count := queue size min: aByteArray size - anInteger + 1.
			  queue next: count into: aByteArray startingAt: anInteger.
			  room signal.
			  count ]
]

{ #category : 'sending' }
H2MemoryTransport >> send: aByteArray count: count within: seconds [

	| start sent |
	start := Time millisecondClockValue.
	sent := 0.
	[ sent < count ] whileTrue: [
			| size |
			(self isLeft or: [ peer isLeft ]) ifTrue: [ H2TransportError signal: 'The other side has closed the connection' ].
			size := peer take: aByteArray from: sent + 1 to: count.
			sent := sent + size.
			taken add: size.
			size > 0 ifFalse: [ self waitForRoomSince: (start max: self takenAt) within: seconds ] ]
]

{ #category : 'private' }
H2MemoryTransport >> take: aByteArray from: start to: stop [

	^ mutex critical: [
			  | count |
			  count := stop - start + 1 min: capacity - queue size.
			  count > 0 ifTrue: [ queue nextPutAll: aByteArray startingAt: start count: count ].
			  arrived signal.
			  count max: 0 ]
]

{ #category : 'receiving' }
H2MemoryTransport >> waitForInput: milliseconds [

	(queue isNotEmpty or: [ self isOpen not ]) ifTrue: [ ^ self ].
	arrived waitTimeoutMilliseconds: milliseconds
]

{ #category : 'private' }
H2MemoryTransport >> waitForRoom: milliseconds [
	"Answers whether the time is over."

	^ room waitTimeoutMilliseconds: milliseconds
]

{ #category : 'private' }
H2MemoryTransport >> waitForRoomSince: aTime within: seconds [

	| rest |
	rest := (seconds * 1000) rounded - (Time millisecondsSince: aTime).
	(rest <= 0 or: [ peer waitForRoom: rest ]) ifTrue: [ H2TransportError signal: 'The other side does not read' ]
]

{ #category : 'private' }
H2MemoryTransport >> wakeAll [

	arrived signal.
	room signal
]

{ #category : 'receiving' }
H2MemoryTransport >> wakeReader [

	arrived signal
]
