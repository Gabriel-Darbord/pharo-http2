"
I am a step in the tree that HPACKHuffmanCodec decodes with. An inner node has a child for each value of the next eight bits. A leaf has a symbol, and the number of those bits that belong to it.

	HPACKHuffmanNode symbol: $a bitCount: 5
"
Class {
	#name : 'HPACKHuffmanNode',
	#superclass : 'Object',
	#instVars : [
		'children',
		'symbol',
		'bitCount'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'instance creation' }
HPACKHuffmanNode class >> inner [

	^ self new beInner
]

{ #category : 'instance creation' }
HPACKHuffmanNode class >> symbol: aCharacter bitCount: anInteger [

	^ self new setSymbol: aCharacter bitCount: anInteger
]

{ #category : 'initialization' }
HPACKHuffmanNode >> beInner [

	children := Array new: 256
]

{ #category : 'accessing' }
HPACKHuffmanNode >> bitCount [
	"How many of the last eight bits belong to my symbol."

	^ bitCount
]

{ #category : 'accessing' }
HPACKHuffmanNode >> childAt: aByte [
	"nil when no code starts with these bits."

	^ children at: aByte + 1
]

{ #category : 'accessing' }
HPACKHuffmanNode >> childAt: aByte put: aNode [
	"Answers the child."

	^ children at: aByte + 1 put: aNode
]

{ #category : 'testing' }
HPACKHuffmanNode >> isLeaf [

	^ children isNil
]

{ #category : 'initialization' }
HPACKHuffmanNode >> setSymbol: aCharacter bitCount: anInteger [

	symbol := aCharacter.
	bitCount := anInteger
]

{ #category : 'accessing' }
HPACKHuffmanNode >> symbol [

	^ symbol
]
