"
I collect the bytes of frames that leave together, in one ByteArray that is used again and again.

	| buffer |
	buffer := H2Buffer new.
	buffer uint24: 5; uint8: 1; uint32: 7.
	buffer contents
"
Class {
	#name : 'H2Buffer',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'size'
	],
	#category : 'HTTP2-Core-Support',
	#package : 'HTTP2-Core',
	#tag : 'Support'
}

{ #category : 'accessing' }
H2Buffer >> bytes [
	"Only the first of them count, as many as #size says."

	^ bytes
]

{ #category : 'accessing' }
H2Buffer >> contents [

	^ bytes copyFrom: 1 to: size
]

{ #category : 'initialization' }
H2Buffer >> initialize [

	super initialize.
	bytes := ByteArray new: 1024.
	size := 0
]

{ #category : 'testing' }
H2Buffer >> isEmpty [

	^ size = 0
]

{ #category : 'private' }
H2Buffer >> makeRoomFor: count [

	| larger |
	size + count <= bytes size ifTrue: [ ^ self ].
	larger := ByteArray new: 2 * (size + count).
	larger
		replaceFrom: 1
		to: size
		with: bytes
		startingAt: 1.
	bytes := larger
]

{ #category : 'writing' }
H2Buffer >> next: count from: aByteQueue [

	self makeRoomFor: count.
	aByteQueue next: count into: bytes startingAt: size + 1.
	size := size + count
]

{ #category : 'writing' }
H2Buffer >> nextPutAll: aByteArray [

	self nextPutAll: aByteArray startingAt: 1 count: aByteArray size
]

{ #category : 'writing' }
H2Buffer >> nextPutAll: aByteArray startingAt: anInteger count: count [

	self makeRoomFor: count.
	bytes
		replaceFrom: size + 1
		to: size + count
		with: aByteArray
		startingAt: anInteger.
	size := size + count
]

{ #category : 'removing' }
H2Buffer >> removeAll [

	size := 0
]

{ #category : 'accessing' }
H2Buffer >> size [

	^ size
]

{ #category : 'writing' }
H2Buffer >> uint16: anInteger [

	self
		uint8: (anInteger bitShift: -8);
		uint8: (anInteger bitAnd: 255)
]

{ #category : 'writing' }
H2Buffer >> uint24: anInteger [

	self
		uint8: (anInteger bitShift: -16);
		uint16: (anInteger bitAnd: 65535)
]

{ #category : 'writing' }
H2Buffer >> uint32: anInteger [

	self
		uint16: (anInteger bitShift: -16);
		uint16: (anInteger bitAnd: 65535)
]

{ #category : 'writing' }
H2Buffer >> uint8: anInteger [

	self makeRoomFor: 1.
	size := size + 1.
	bytes at: size put: anInteger
]
