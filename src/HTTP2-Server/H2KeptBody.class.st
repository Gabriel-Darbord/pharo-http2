"
I am a body that has come as a whole and is kept in memory until Zinc makes an entity of it. An H2BodyReadStream reads from me as from an H2Stream.

	body := H2KeptBody new.
	body add: #[ 1 2 3 ].
	(H2BodyReadStream on: body) upToEnd

Zinc makes room for all of a body as soon as it knows the length. A client could announce much and send nothing, so Zinc gets a body only when it is here.

I let go of what was read, piece by piece, so the entity and I do not hold all bytes twice.

- used: how many bytes of my first piece were read.
"
Class {
	#name : 'H2KeptBody',
	#superclass : 'Object',
	#instVars : [
		'pieces',
		'used',
		'size',
		'readSize'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'adding' }
H2KeptBody >> add: aByteArray [
	"An empty piece would look like the end."

	aByteArray ifEmpty: [ ^ self ].
	pieces addLast: aByteArray.
	size := size + aByteArray size
]

{ #category : 'reading' }
H2KeptBody >> atEnd [

	^ pieces isEmpty
]

{ #category : 'initialization' }
H2KeptBody >> initialize [

	super initialize.
	pieces := OrderedCollection new.
	used := size := readSize := 0
]

{ #category : 'reading' }
H2KeptBody >> readInto: aByteArray startingAt: anInteger count: count [
	"From one piece at most. Answers how many bytes there were, and 0 only at the end."

	| piece read |
	pieces ifEmpty: [ ^ 0 ].
	piece := pieces first.
	read := count min: piece size - used.
	aByteArray
		replaceFrom: anInteger
		to: anInteger + read - 1
		with: piece
		startingAt: used + 1.
	used := used + read.
	readSize := readSize + read.
	used = piece size ifTrue: [
			pieces removeFirst.
			used := 0 ].
	^ read
]

{ #category : 'reading' }
H2KeptBody >> readSize [

	^ readSize
]

{ #category : 'accessing' }
H2KeptBody >> size [
	"Of all pieces, also of those that were read."

	^ size
]

{ #category : 'reading' }
H2KeptBody >> stopReading [

	pieces removeAll
]

{ #category : 'reading' }
H2KeptBody >> unreadSize [

	^ size - readSize
]
