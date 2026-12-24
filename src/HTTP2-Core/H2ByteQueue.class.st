"
I keep bytes in one ByteArray until they are taken, the first ones first. Many small additions so cost no more memory than their bytes.

	| queue buffer |
	queue := H2ByteQueue new.
	queue nextPutAll: #[ 1 2 3 4 ] startingAt: 1 count: 4.
	buffer := ByteArray new: 2.
	queue next: 2 into: buffer startingAt: 1.
	buffer

I have no lock. Whoever shares me between processes needs one.
"
Class {
	#name : 'H2ByteQueue',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'start',
		'stop'
	],
	#category : 'HTTP2-Core-Support',
	#package : 'HTTP2-Core',
	#tag : 'Support'
}

{ #category : 'initialization' }
H2ByteQueue >> initialize [

	super initialize.
	self removeAll
]

{ #category : 'testing' }
H2ByteQueue >> isEmpty [

	^ stop < start
]

{ #category : 'testing' }
H2ByteQueue >> isNotEmpty [

	^ stop >= start
]

{ #category : 'private' }
H2ByteQueue >> makeRoomFor: count [
	"Moves the bytes to the front, or to a larger ByteArray, when there is no room behind them."

	| size needed larger |
	stop + count <= bytes size ifTrue: [ ^ self ].
	size := self size.
	needed := size + count.
	larger := needed * 2 > bytes size
		          ifTrue: [ ByteArray new: (needed * 3 // 2 max: 64) ]
		          ifFalse: [ bytes ].
	larger
		replaceFrom: 1
		to: size
		with: bytes
		startingAt: start.
	bytes := larger.
	start := 1.
	stop := size
]

{ #category : 'removing' }
H2ByteQueue >> next: count into: aByteArray startingAt: anInteger [
	"Send me only when I have so many bytes."

	aByteArray
		replaceFrom: anInteger
		to: anInteger + count - 1
		with: bytes
		startingAt: start.
	self skip: count
]

{ #category : 'adding' }
H2ByteQueue >> nextPutAll: aByteArray startingAt: anInteger count: count [

	self makeRoomFor: count.
	bytes
		replaceFrom: stop + 1
		to: stop + count
		with: aByteArray
		startingAt: anInteger.
	stop := stop + count
]

{ #category : 'accessing' }
H2ByteQueue >> peek [
	"The first byte. It stays."

	^ bytes at: start
]

{ #category : 'removing' }
H2ByteQueue >> removeAll [

	bytes := #[  ].
	start := 1.
	stop := 0
]

{ #category : 'accessing' }
H2ByteQueue >> size [

	^ stop - start + 1
]

{ #category : 'removing' }
H2ByteQueue >> skip: count [
	"An empty queue keeps no large ByteArray."

	start := start + count.
	self isEmpty ifFalse: [ ^ self ].
	start := 1.
	stop := 0.
	bytes size > 4096 ifTrue: [ bytes := #[  ] ]
]
