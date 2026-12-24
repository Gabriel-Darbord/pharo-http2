"
I am the body that goes out on an H2Stream, as a binary write stream. The entities of Zinc write to me.

	(H2BodyWriteStream on: stream)
		nextPutAll: 'Hello' asByteArray;
		flush

I collect small writes, so that #nextPut: costs no frame of its own. #flush sends what I have. Writing waits while the other side does not read, and signals H2StreamEnded when it wants nothing more.
"
Class {
	#name : 'H2BodyWriteStream',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'buffer',
		'flushed',
		'used'
	],
	#category : 'HTTP2-Core-Zinc',
	#package : 'HTTP2-Core',
	#tag : 'Zinc'
}

{ #category : 'accessing' }
H2BodyWriteStream class >> bufferSize [

	^ 4096
]

{ #category : 'instance creation' }
H2BodyWriteStream class >> on: anH2Stream [

	^ self basicNew initializeStream: anH2Stream
]

{ #category : 'accessing' }
H2BodyWriteStream >> binary [
	"I always am."

	
]

{ #category : 'accessing' }
H2BodyWriteStream >> close [
	"The body is complete when its entity is written, not before."

	self flush
]

{ #category : 'accessing' }
H2BodyWriteStream >> flush [

	used = 0 ifTrue: [ ^ self ].
	stream write: buffer startingAt: 1 count: used.
	flushed := flushed + used.
	used := 0
]

{ #category : 'initialization' }
H2BodyWriteStream >> initializeStream: anH2Stream [

	self initialize.
	stream := anH2Stream.
	buffer := ByteArray new: self class bufferSize.
	used := flushed := 0
]

{ #category : 'testing' }
H2BodyWriteStream >> isBinary [

	^ true
]

{ #category : 'testing' }
H2BodyWriteStream >> isStream [

	^ true
]

{ #category : 'accessing' }
H2BodyWriteStream >> next: count putAll: bytesOrString [

	^ self next: count putAll: bytesOrString startingAt: 1
]

{ #category : 'accessing' }
H2BodyWriteStream >> next: count putAll: bytesOrString startingAt: anInteger [
	"The entities of Zinc also write characters that are bytes."

	used + count > buffer size ifTrue: [ self flush ].
	count > buffer size ifTrue: [
			stream write: bytesOrString asByteArray startingAt: anInteger count: count.
			flushed := flushed + count.
			^ bytesOrString ].
	buffer
		replaceFrom: used + 1
		to: used + count
		with: bytesOrString asByteArray
		startingAt: anInteger.
	used := used + count.
	^ bytesOrString
]

{ #category : 'accessing' }
H2BodyWriteStream >> nextPut: byteOrCharacter [

	used = buffer size ifTrue: [ self flush ].
	used := used + 1.
	buffer at: used put: byteOrCharacter asInteger.
	^ byteOrCharacter
]

{ #category : 'accessing' }
H2BodyWriteStream >> nextPutAll: bytesOrString [

	^ self next: bytesOrString size putAll: bytesOrString startingAt: 1
]

{ #category : 'accessing' }
H2BodyWriteStream >> position [
	"How many bytes I got."

	^ flushed + used
]

{ #category : 'writing' }
H2BodyWriteStream >> space [

	self nextPut: Character space
]
