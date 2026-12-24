"
I write the header blocks of one HTTP/2 connection, compressed with HPACK (RFC 7541). I keep the headers I have written in a table, so a header that comes again takes one or two bytes.

	| encoder block |
	encoder := HPACKEncoder new.
	block := encoder encode: {
		HPACKHeader name: ':method' value: 'POST'.
		HPACKHeader name: 'x-tenant' value: 'blue' }.
	HPACKDecoder new decode: block

Some headers never enter a table, mine or that of an intermediary: the sensitive ones, and those that hold a secret by their name, such as authorization. Others are different in each request, such as :path, and would only push useful ones out.
"
Class {
	#name : 'HPACKEncoder',
	#superclass : 'Object',
	#instVars : [
		'table',
		'tableSizeLimit',
		'smallestNewSize',
		'stream'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'accessing' }
HPACKEncoder class >> changingNames [
	"Headers whose value seldom comes twice. In the table they would push out useful ones."

	^ #( ':path' 'age' 'content-length' 'content-range' 'date' 'etag' 'if-modified-since' 'if-none-match' 'last-modified'
	     'location' )
]

{ #category : 'accessing' }
HPACKEncoder class >> secretNames [
	"Headers that hold a secret, whoever writes them (RFC 7541, 7.1.3)."

	^ #( 'authorization' 'proxy-authorization' 'set-cookie' )
]

{ #category : 'encoding' }
HPACKEncoder >> encode: headers [
	"Answers the bytes of a block with these headers in their order."

	^ ByteArray streamContents: [ :aStream |
			  stream := aStream.
			  self writeSizeUpdates.
			  headers do: [ :each | self writeHeader: each ] ]
]

{ #category : 'private' }
HPACKEncoder >> indexOf: aHeader [

	| static |
	static := HPACKStaticTable default.
	^ (static indexOf: aHeader) ifNil: [ (table indexOf: aHeader) ifNotNil: [ :index | static count + index ] ]
]

{ #category : 'private' }
HPACKEncoder >> indexOfName: aString [

	| static |
	static := HPACKStaticTable default.
	^ (static indexOfName: aString) ifNil: [ (table indexOfName: aString) ifNotNil: [ :index | static count + index ] ]
]

{ #category : 'initialization' }
HPACKEncoder >> initialize [

	super initialize.
	table := HPACKSearchableTable new.
	tableSizeLimit := table maximumSize
]

{ #category : 'testing' }
HPACKEncoder >> isSecret: aHeader [
	"A short cookie can be guessed byte by byte from the size of a block, so it is a secret too."

	^ aHeader isSensitive or: [
		  (self class secretNames includes: aHeader name) or: [ aHeader name = 'cookie' and: [ aHeader value size < 20 ] ] ]
]

{ #category : 'testing' }
HPACKEncoder >> isWorthKeeping: aHeader [
	"A header that takes most of the table would push out all the others."

	^ aHeader size <= (table maximumSize * 3 // 4) and: [ (self class changingNames includes: aHeader name) not ]
]

{ #category : 'accessing' }
HPACKEncoder >> maximumTableSize: anInteger [
	"The other side allows a table of this size. My next block says which size I use, when it changes (RFC 7541, 4.2)."

	self useTableSize: (anInteger min: tableSizeLimit)
]

{ #category : 'accessing' }
HPACKEncoder >> table [
	"The headers that I keep."

	^ table
]

{ #category : 'accessing' }
HPACKEncoder >> tableSizeLimit: anInteger [
	"The largest table that I keep, even if the other side allows more."

	tableSizeLimit := anInteger.
	self useTableSize: (table maximumSize min: anInteger)
]

{ #category : 'private' }
HPACKEncoder >> useTableSize: anInteger [

	anInteger = table maximumSize ifTrue: [ ^ self ].
	smallestNewSize := smallestNewSize ifNil: [ anInteger ] ifNotNil: [ :smallest | smallest min: anInteger ].
	table maximumSize: anInteger
]

{ #category : 'private' }
HPACKEncoder >> writeHeader: aHeader [

	(self isSecret: aHeader) ifTrue: [ ^ self writeLiteral: aHeader prefix: 4 pattern: 2r00010000 ].
	(self indexOf: aHeader) ifNotNil: [ :index | ^ self writeInteger: index prefix: 7 pattern: 2r10000000 ].
	(self isWorthKeeping: aHeader) ifFalse: [ ^ self writeLiteral: aHeader prefix: 4 pattern: 0 ].
	self writeLiteral: aHeader prefix: 6 pattern: 2r01000000.
	table add: aHeader
]

{ #category : 'private' }
HPACKEncoder >> writeInteger: anInteger prefix: bitCount pattern: pattern [
	"The first bits of the byte are the pattern. The number starts in the others (RFC 7541, 5.1)."

	| mask rest |
	mask := (1 bitShift: bitCount) - 1.
	anInteger < mask ifTrue: [ ^ stream nextPut: pattern + anInteger ].
	stream nextPut: pattern + mask.
	rest := anInteger - mask.
	[ rest >= 128 ] whileTrue: [
			stream nextPut: (rest bitAnd: 127) + 128.
			rest := rest bitShift: -7 ].
	stream nextPut: rest
]

{ #category : 'private' }
HPACKEncoder >> writeLiteral: aHeader prefix: bitCount pattern: anInteger [

	| index |
	index := self indexOfName: aHeader name.
	self writeInteger: (index ifNil: [ 0 ]) prefix: bitCount pattern: anInteger.
	index ifNil: [ self writeString: aHeader name ].
	self writeString: aHeader value
]

{ #category : 'private' }
HPACKEncoder >> writeSizeUpdate: anInteger [

	self writeInteger: anInteger prefix: 5 pattern: 2r00100000
]

{ #category : 'private' }
HPACKEncoder >> writeSizeUpdates [
	"The smallest size since the last block comes first, for the other side has to drop the headers that I have dropped."

	smallestNewSize ifNil: [ ^ self ].
	smallestNewSize < table maximumSize ifTrue: [ self writeSizeUpdate: smallestNewSize ].
	self writeSizeUpdate: table maximumSize.
	smallestNewSize := nil
]

{ #category : 'private' }
HPACKEncoder >> writeString: aString [
	"In the Huffman code when that is shorter."

	| codec size |
	aString isWideString ifTrue: [ HPACKError signal: 'A header has a character that is not a byte' ].
	codec := HPACKHuffmanCodec default.
	size := codec encodedSizeOf: aString.
	size < aString size
		ifTrue: [
				self writeInteger: size prefix: 7 pattern: 128.
				stream nextPutAll: (codec encode: aString) ]
		ifFalse: [
				self writeInteger: aString size prefix: 7 pattern: 0.
				stream nextPutAll: aString asByteArray ]
]
