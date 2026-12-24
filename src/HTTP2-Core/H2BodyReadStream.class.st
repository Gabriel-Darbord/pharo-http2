"
I am the body that comes on an H2Stream, as a binary read stream. The entities of Zinc read from me.

	exchange := client getAsync: '/large'.
	body := exchange response entity stream.
	[ body atEnd ] whileFalse: [ Transcript show: body nextAvailable size; cr ]

Reading waits for the bytes. H2StreamEnded says that the body will never be complete.

I keep a few bytes that I have read from the stream, so that #next is quick.

- buffer: these bytes, from position + 1 to limit.
"
Class {
	#name : 'H2BodyReadStream',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'buffer',
		'limit',
		'used'
	],
	#category : 'HTTP2-Core-Zinc',
	#package : 'HTTP2-Core',
	#tag : 'Zinc'
}

{ #category : 'accessing' }
H2BodyReadStream class >> bufferSize [

	^ 4096
]

{ #category : 'instance creation' }
H2BodyReadStream class >> on: anH2Stream [

	^ self basicNew initializeStream: anH2Stream
]

{ #category : 'testing' }
H2BodyReadStream >> atEnd [
	"Waits until that is known."

	^ used >= limit and: [ stream atEnd ]
]

{ #category : 'accessing' }
H2BodyReadStream >> binary [
	"I always am."

	
]

{ #category : 'accessing' }
H2BodyReadStream >> close [
	"Nobody reads me any more."

	used := limit := 0.
	stream stopReading
]

{ #category : 'accessing' }
H2BodyReadStream >> contents [
	"What is left."

	^ self upToEnd
]

{ #category : 'private' }
H2BodyReadStream >> fillBuffer [

	buffer ifEmpty: [ buffer := ByteArray new: self class bufferSize ].
	used := 0.
	limit := stream readInto: buffer startingAt: 1 count: buffer size
]

{ #category : 'initialization' }
H2BodyReadStream >> initializeStream: anH2Stream [

	self initialize.
	stream := anH2Stream.
	buffer := #[  ].
	used := limit := 0
]

{ #category : 'testing' }
H2BodyReadStream >> isBinary [

	^ true
]

{ #category : 'testing' }
H2BodyReadStream >> isStream [

	^ true
]

{ #category : 'accessing' }
H2BodyReadStream >> next [
	"The next byte, or nil at the end."

	used >= limit ifTrue: [
			self fillBuffer.
			limit = 0 ifTrue: [ ^ nil ] ].
	used := used + 1.
	^ buffer at: used
]

{ #category : 'accessing' }
H2BodyReadStream >> next: count [
	"Fewer bytes at the end."

	^ self next: count into: (ByteArray new: count)
]

{ #category : 'accessing' }
H2BodyReadStream >> next: count into: aByteArray [

	^ self next: count into: aByteArray startingAt: 1
]

{ #category : 'accessing' }
H2BodyReadStream >> next: count into: aByteArray startingAt: anInteger [
	"Answers a shorter copy when there are fewer bytes."

	| read |
	read := self readInto: aByteArray startingAt: anInteger count: count.
	^ read = count
		  ifTrue: [ aByteArray ]
		  ifFalse: [ aByteArray copyFrom: 1 to: anInteger + read - 1 ]
]

{ #category : 'accessing' }
H2BodyReadStream >> nextAvailable [
	"The bytes that are here, or the next ones that come. Empty only at the end."

	| bytes count |
	used < limit ifTrue: [
			bytes := buffer copyFrom: used + 1 to: limit.
			used := limit.
			^ bytes ].
	stream atEnd ifTrue: [ ^ #[  ] ].
	bytes := ByteArray new: stream unreadSize.
	count := stream readInto: bytes startingAt: 1 count: bytes size.
	^ bytes first: count
]

{ #category : 'accessing' }
H2BodyReadStream >> peek [
	"nil at the end."

	self atEnd ifTrue: [ ^ nil ].
	used >= limit ifTrue: [ self fillBuffer ].
	^ buffer at: used + 1
]

{ #category : 'accessing' }
H2BodyReadStream >> position [
	"How many bytes were read from me."

	^ stream readSize - (limit - used)
]

{ #category : 'accessing' }
H2BodyReadStream >> readInto: aByteArray startingAt: anInteger count: count [
	"Waits until there are so many bytes, or the body ends. Answers how many there were."

	| read |
	read := count min: limit - used.
	aByteArray
		replaceFrom: anInteger
		to: anInteger + read - 1
		with: buffer
		startingAt: used + 1.
	used := used + read.
	[ read < count ] whileTrue: [
			| more |
			more := stream readInto: aByteArray startingAt: anInteger + read count: count - read.
			more = 0 ifTrue: [ ^ read ].
			read := read + more ].
	^ read
]

{ #category : 'accessing' }
H2BodyReadStream >> skip: count [

	count timesRepeat: [ self next ]
]

{ #category : 'accessing' }
H2BodyReadStream >> upTo: aByte [

	^ ByteArray streamContents: [ :out |
			  | byte |
			  [ (byte := self next) isNil or: [ byte = aByte ] ] whileFalse: [ out nextPut: byte ] ]
]

{ #category : 'accessing' }
H2BodyReadStream >> upToEnd [

	^ ByteArray streamContents: [ :out |
			  | bytes |
			  [ (bytes := self nextAvailable) isEmpty ] whileFalse: [ out nextPutAll: bytes ] ]
]
