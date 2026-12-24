"
I let the body streams of this library work on a whole H2Transport, without HTTP/2. So Zinc can write and read HTTP/1.1 messages on it.

	channel := H2TransportChannel on: transport timeout: 30 deadline: nil.
	ZnResponse readFrom: (H2BodyReadStream on: channel)

- timeout: how many seconds the other side can do nothing, or nil;
- deadline: the value of the millisecond clock when all has to be over, or nil;
- bytes: what has come and was not read yet, from start to stop.
"
Class {
	#name : 'H2TransportChannel',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'timeout',
		'deadline',
		'bytes',
		'start',
		'stop',
		'readSize'
	],
	#category : 'HTTP2-Client-Zinc',
	#package : 'HTTP2-Client',
	#tag : 'Zinc'
}

{ #category : 'instance creation' }
H2TransportChannel class >> on: anH2Transport timeout: seconds deadline: milliseconds [

	^ self basicNew initializeTransport: anH2Transport timeout: seconds deadline: milliseconds
]

{ #category : 'reading' }
H2TransportChannel >> atEnd [
	"Waits until that is known."

	| since |
	since := Time millisecondClockValue.
	[ self unreadSize > 0 ] whileFalse: [
			start := 1.
			stop := transport receiveInto: bytes startingAt: 1.
			stop = 0 ifTrue: [
					transport isOpen ifFalse: [ ^ true ].
					self waitForInputSince: since ] ].
	^ false
]

{ #category : 'initialization' }
H2TransportChannel >> initializeTransport: anH2Transport timeout: seconds deadline: milliseconds [

	self initialize.
	transport := anH2Transport.
	timeout := seconds.
	deadline := milliseconds.
	bytes := ByteArray new: 16384.
	start := 1.
	stop := readSize := 0
]

{ #category : 'reading' }
H2TransportChannel >> readInto: aByteArray startingAt: anInteger count: count [
	"What is here, or the next bytes that come. Answers how many, 0 only at the end."

	| read |
	self atEnd ifTrue: [ ^ 0 ].
	read := count min: self unreadSize.
	aByteArray
		replaceFrom: anInteger
		to: anInteger + read - 1
		with: bytes
		startingAt: start.
	start := start + read.
	readSize := readSize + read.
	^ read
]

{ #category : 'accessing' }
H2TransportChannel >> readSize [

	^ readSize
]

{ #category : 'reading' }
H2TransportChannel >> stopReading [

	transport closeSoon
]

{ #category : 'accessing' }
H2TransportChannel >> unreadSize [

	^ stop - start + 1
]

{ #category : 'private' }
H2TransportChannel >> waitForInputSince: milliseconds [

	| now rest |
	now := Time millisecondClockValue.
	rest := 1000.
	timeout ifNotNil: [ rest := rest min: (timeout * 1000) rounded - (now - milliseconds) ].
	deadline ifNotNil: [ rest := rest min: deadline - now ].
	rest > 0 ifFalse: [ (H2Timeout code: H2ErrorCode cancel text: 'The server took too long') signal ].
	transport waitForInput: rest
]

{ #category : 'writing' }
H2TransportChannel >> write: aByteArray startingAt: anInteger count: count [

	transport send: (aByteArray copyFrom: anInteger to: anInteger + count - 1) count: count within: (timeout ifNil: [ 3600 ])
]
