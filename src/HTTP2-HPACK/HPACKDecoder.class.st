"
I read the header blocks of one HTTP/2 connection, which are compressed with HPACK (RFC 7541). A block refers to those before it, so I must read all of them, in their order.

	HPACKDecoder new decode: #[ 16r88 ]

answers one header, ':status' with '200'.

A few bytes can stand for very many headers. #maximumListSize: says how large the headers of one block may be. After HPACKListTooLarge I can read the next block; after any other HPACKError I cannot.
"
Class {
	#name : 'HPACKDecoder',
	#superclass : 'Object',
	#instVars : [
		'table',
		'maximumTableSize',
		'maximumListSize',
		'needsSizeUpdate',
		'bytes',
		'position',
		'headers',
		'listSize'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'private' }
HPACKDecoder >> accepts: anInteger [

	^ maximumListSize isNil or: [ anInteger <= maximumListSize ]
]

{ #category : 'private' }
HPACKDecoder >> atEnd [

	^ position > bytes size
]

{ #category : 'decoding' }
HPACKDecoder >> decode: aByteArray [
	"Answers the headers of the block in their order."

	bytes := aByteArray.
	position := 1.
	listSize := 0.
	headers := OrderedCollection new.
	self readSizeUpdates.
	[ self atEnd ] whileFalse: [ self readHeader ].
	(self accepts: listSize) ifFalse: [
		HPACKListTooLarge signal: ('The headers are larger than {1} bytes' format: { maximumListSize }) ].
	^ headers asArray
]

{ #category : 'private' }
HPACKDecoder >> emit: aHeader [
	"A list that is too large is still read, for the sake of the table, but not kept."

	listSize := listSize + aHeader size.
	(self accepts: listSize) ifTrue: [ headers add: aHeader ]
]

{ #category : 'private' }
HPACKDecoder >> headerAt: anInteger [
	"The dynamic table comes after the static one, whose first index is 1."

	| static |
	anInteger = 0 ifTrue: [ HPACKError signal: 'A header block uses the index 0' ].
	static := HPACKStaticTable default.
	^ anInteger <= static count
		  ifTrue: [ static headerAt: anInteger ]
		  ifFalse: [ table headerAt: anInteger - static count ]
]

{ #category : 'initialization' }
HPACKDecoder >> initialize [

	super initialize.
	table := HPACKDynamicTable new.
	maximumTableSize := table maximumSize.
	needsSizeUpdate := false
]

{ #category : 'accessing' }
HPACKDecoder >> maximumListSize [

	^ maximumListSize
]

{ #category : 'accessing' }
HPACKDecoder >> maximumListSize: anInteger [
	"How large the headers of one block may be, or nil for no limit. Each header counts for its name, its value and 32 bytes, as in SETTINGS_MAX_HEADER_LIST_SIZE."

	maximumListSize := anInteger
]

{ #category : 'accessing' }
HPACKDecoder >> maximumTableSize [

	^ maximumTableSize
]

{ #category : 'accessing' }
HPACKDecoder >> maximumTableSize: anInteger [
	"The largest table that I allow, once the other side knows of it. When its table is larger now, its next block has to start with the new size (RFC 9113, 4.3.1)."

	maximumTableSize := anInteger.
	needsSizeUpdate := table maximumSize > anInteger
]

{ #category : 'private' }
HPACKDecoder >> next [

	| byte |
	byte := self peek.
	position := position + 1.
	^ byte
]

{ #category : 'private' }
HPACKDecoder >> peek [

	^ bytes at: position ifAbsent: [ HPACKError signal: 'A header block ends too early' ]
]

{ #category : 'private' }
HPACKDecoder >> readHeader [
	"The first bits say what follows (RFC 7541, 6)."

	| byte |
	byte := self peek.
	byte >= 2r10000000 ifTrue: [ ^ self emit: (self headerAt: (self readIntegerWithPrefix: 7)) ].
	byte >= 2r01000000 ifTrue: [ ^ self readLiteralForTable ].
	byte >= 2r00100000 ifTrue: [ ^ HPACKError signal: 'The table size changes after the first header of a block' ].
	self emit: (self readLiteralWithPrefix: 4 sensitive: byte >= 2r00010000)
]

{ #category : 'private' }
HPACKDecoder >> readIntegerWithPrefix: bitCount [
	"A number that does not fit in the last bits of the first byte goes on in the next ones, seven bits in each (RFC 7541, 5.1). No number of HTTP/2 needs more than five of them."

	| mask result shift byte |
	mask := (1 bitShift: bitCount) - 1.
	result := self next bitAnd: mask.
	result < mask ifTrue: [ ^ result ].
	shift := 0.
	[
		shift > 28 ifTrue: [ HPACKError signal: 'A number in a header block is too long' ].
		byte := self next.
		result := result + ((byte bitAnd: 127) bitShift: shift).
		shift := shift + 7.
		byte >= 128 ] whileTrue.
	^ result
]

{ #category : 'private' }
HPACKDecoder >> readLiteralForTable [

	| header |
	header := self readLiteralWithPrefix: 6 sensitive: false.
	table add: header.
	self emit: header
]

{ #category : 'private' }
HPACKDecoder >> readLiteralWithPrefix: bitCount sensitive: aBoolean [

	| index name value |
	index := self readIntegerWithPrefix: bitCount.
	name := index = 0
		        ifTrue: [ self readString ]
		        ifFalse: [ (self headerAt: index) name ].
	value := self readString.
	^ aBoolean
		  ifTrue: [ HPACKHeader sensitiveName: name value: value ]
		  ifFalse: [ HPACKHeader name: name value: value ]
]

{ #category : 'private' }
HPACKDecoder >> readSizeUpdate [

	| size |
	size := self readIntegerWithPrefix: 5.
	size > maximumTableSize ifTrue: [ HPACKError signal: 'A header block asks for a larger table than was allowed' ].
	table maximumSize: size.
	needsSizeUpdate := false
]

{ #category : 'private' }
HPACKDecoder >> readSizeUpdates [
	"They come before the first header (RFC 7541, 4.2)."

	[ self atEnd not and: [ (self peek bitAnd: 2r11100000) = 2r00100000 ] ] whileTrue: [ self readSizeUpdate ].
	needsSizeUpdate ifTrue: [ HPACKError signal: 'A header block does not start with the smaller table size that was asked for' ]
]

{ #category : 'private' }
HPACKDecoder >> readString [

	| isHuffman size start |
	isHuffman := self peek >= 128.
	size := self readIntegerWithPrefix: 7.
	start := position.
	position := position + size.
	position > (bytes size + 1) ifTrue: [ HPACKError signal: 'A string goes on after the end of its header block' ].
	^ isHuffman
		  ifTrue: [ HPACKHuffmanCodec default decode: bytes from: start to: position - 1 ]
		  ifFalse: [ (bytes copyFrom: start to: position - 1) asString ]
]

{ #category : 'accessing' }
HPACKDecoder >> table [
	"The headers that I keep."

	^ table
]
