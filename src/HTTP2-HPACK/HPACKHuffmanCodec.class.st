"
I read and write strings in the Huffman code of HPACK (RFC 7541, appendix B), which gives fewer bits to the characters that are common in headers.

	| codec |
	codec := HPACKHuffmanCodec default.
	codec decode: (codec encode: 'www.example.com')
"
Class {
	#name : 'HPACKHuffmanCodec',
	#superclass : 'Object',
	#instVars : [
		'codes',
		'lengths',
		'root'
	],
	#classInstVars : [
		'default'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'private' }
HPACKHuffmanCodec class >> codeLengths [
	"How many bits the code of each byte has, from 0 to 255. The codes themselves follow from it."

	^ #[
		13 23 28 28 28 28 28 28 28 24 30 28 28 30 28 28
		28 28 28 28 28 28 30 28 28 28 28 28 28 28 28 28
		6 10 10 12 13 6 8 11 10 10 8 11 8 6 6 6
		5 5 5 6 6 6 6 6 6 6 7 8 15 6 12 10
		13 6 7 7 7 7 7 7 7 7 7 7 7 7 7 7
		7 7 7 7 7 7 7 7 8 7 8 13 19 13 14 6
		15 5 6 5 6 5 6 6 6 5 7 7 6 6 6 5
		6 7 6 5 5 6 7 7 7 7 7 15 11 14 13 28
		20 22 20 20 22 22 22 23 22 23 23 23 23 23 24 23
		24 24 22 23 24 23 23 23 23 21 22 23 22 23 23 24
		22 21 20 22 22 23 23 21 23 22 22 24 21 22 23 23
		21 21 22 21 23 22 23 23 20 22 22 22 23 22 22 23
		26 26 20 19 22 23 22 25 26 26 26 27 27 26 24 25
		19 21 26 27 27 26 27 24 21 21 26 26 28 27 27 27
		20 24 20 21 22 21 21 23 22 22 25 25 24 24 26 23
		26 27 26 26 27 27 27 27 27 28 27 27 27 27 27 26 ]
]

{ #category : 'accessing' }
HPACKHuffmanCodec class >> default [

	^ default ifNil: [ default := self new ]
]

{ #category : 'class initialization' }
HPACKHuffmanCodec class >> initialize [
	"Pharo sends this when it loads me, so that a tree of an older version does not stay."

	default := nil
]

{ #category : 'initialization' }
HPACKHuffmanCodec >> addLeafFor: aCharacter code: code length: length [
	"A leaf stands at each value that the bits after its code can have."

	| node rest leaf first |
	node := root.
	rest := length.
	[ rest > 8 ] whileTrue: [
			rest := rest - 8.
			node := self innerNodeUnder: node at: ((code bitShift: rest negated) bitAnd: 255) ].
	leaf := HPACKHuffmanNode symbol: aCharacter bitCount: rest.
	first := (code bitShift: 8 - rest) bitAnd: 255.
	first to: first + (1 bitShift: 8 - rest) - 1 do: [ :each | node childAt: each put: leaf ]
]

{ #category : 'initialization' }
HPACKHuffmanCodec >> assignCodes [
	"Shorter codes come before longer ones, and codes of the same length are in the order of their bytes. So the lengths say everything."

	| code |
	code := 0.
	1 to: 30 do: [ :length |
			code := code bitShift: 1.
			lengths withIndexDo: [ :each :index |
					each = length ifTrue: [
							codes at: index put: code.
							self addLeafFor: (Character value: index - 1) code: code length: length.
							code := code + 1 ] ] ]
]

{ #category : 'decoding' }
HPACKHuffmanCodec >> decode: aByteArray [

	^ self decode: aByteArray from: 1 to: aByteArray size
]

{ #category : 'decoding' }
HPACKHuffmanCodec >> decode: aByteArray from: start to: stop [
	"The tree takes eight bits at a step. A code can end inside of them, and what is left starts the next code. The shortest code has five bits, which bounds the size of the string."

	| bits bitCount node output size |
	output := ByteString new: (stop - start + 1) * 8 // 5.
	size := bits := bitCount := 0.
	node := root.
	start to: stop do: [ :index |
			bits := (bits bitShift: 8) bitOr: (aByteArray at: index).
			bitCount := bitCount + 8.
			[ bitCount >= 8 ] whileTrue: [
					node := (node childAt: ((bits bitShift: 8 - bitCount) bitAnd: 255)) ifNil: [ self signalInvalidCode ].
					node isLeaf
						ifTrue: [
								output at: (size := size + 1) put: node symbol.
								bitCount := bitCount - node bitCount.
								node := root ]
						ifFalse: [ bitCount := bitCount - 8 ] ].
			bits := bits bitAnd: (1 bitShift: bitCount) - 1 ].
	[ (node := self leafUnder: node bits: bits count: bitCount) isNotNil ] whileTrue: [
			output at: (size := size + 1) put: node symbol.
			bitCount := bitCount - node bitCount.
			bits := bits bitAnd: (1 bitShift: bitCount) - 1.
			node := root ].
	^ output copyFrom: 1 to: size
]

{ #category : 'encoding' }
HPACKHuffmanCodec >> encode: aString [

	| output size bits bitCount |
	output := ByteArray new: (self encodedSizeOf: aString).
	size := bits := bitCount := 0.
	aString do: [ :each |
			| index |
			index := each asInteger + 1.
			bits := (bits bitShift: (lengths at: index)) bitOr: (codes at: index).
			bitCount := bitCount + (lengths at: index).
			[ bitCount >= 8 ] whileTrue: [
					bitCount := bitCount - 8.
					output at: (size := size + 1) put: (bits bitShift: bitCount negated).
					bits := bits bitAnd: (1 bitShift: bitCount) - 1 ] ].
	bitCount > 0 ifTrue: [ output at: size + 1 put: ((bits bitShift: 8 - bitCount) bitOr: (255 bitShift: bitCount negated)) ].
	^ output
]

{ #category : 'encoding' }
HPACKHuffmanCodec >> encodedSizeOf: aString [

	| bitCount |
	bitCount := 0.
	aString do: [ :each | bitCount := bitCount + (lengths at: each asInteger + 1) ].
	^ bitCount + 7 // 8
]

{ #category : 'initialization' }
HPACKHuffmanCodec >> initialize [

	super initialize.
	lengths := self class codeLengths.
	codes := Array new: 256.
	root := HPACKHuffmanNode inner.
	self assignCodes
]

{ #category : 'initialization' }
HPACKHuffmanCodec >> innerNodeUnder: aNode at: aByte [

	^ (aNode childAt: aByte) ifNil: [ aNode childAt: aByte put: HPACKHuffmanNode inner ]
]

{ #category : 'private' }
HPACKHuffmanCodec >> leafUnder: aNode bits: bits count: bitCount [
	"Fewer than eight bits are left. They hold the end of the last code, short codes, and then the padding: the first bits of the end-of-string code, which are all ones. nil when only the padding is left."

	| child |
	(aNode == root and: [ bits = ((1 bitShift: bitCount) - 1) ]) ifTrue: [ ^ nil ].
	child := aNode childAt: ((bits bitShift: 8 - bitCount) bitAnd: 255).
	(child isNotNil and: [ child isLeaf and: [ child bitCount <= bitCount ] ]) ifFalse: [ self signalInvalidCode ].
	^ child
]

{ #category : 'private' }
HPACKHuffmanCodec >> signalInvalidCode [

	HPACKError signal: 'A string has an invalid Huffman code'
]
