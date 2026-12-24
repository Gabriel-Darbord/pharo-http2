"
I test HPACKHuffmanCodec.
"
Class {
	#name : 'HPACKHuffmanCodecTest',
	#superclass : 'TestCase',
	#instVars : [
		'codec'
	],
	#category : 'HTTP2-HPACK-Tests',
	#package : 'HTTP2-HPACK-Tests'
}

{ #category : 'running' }
HPACKHuffmanCodecTest >> setUp [

	super setUp.
	codec := HPACKHuffmanCodec default
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testEmptyString [

	self assert: (codec encode: '') equals: #[  ].
	self assert: (codec decode: #[  ]) equals: ''
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testEndOfString [
	"RFC 7541, 5.2: the code of the end of the string may not be in one."

	self should: [ codec decode: #[ 16rFF 16rFF 16rFF 16rFF ] ] raise: HPACKError
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testEveryByte [

	| string |
	string := (0 to: 255) asByteArray asString.
	self assert: (codec decode: (codec encode: string)) equals: string.
	string do: [ :each | self assert: (codec decode: (codec encode: each asString)) equals: each asString ]
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testExampleOfRFC [

	self assert: (codec encode: 'www.example.com') equals: (ByteArray readHexFrom: 'f1e3c2e5f23a6ba0ab90f4ff')
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testLongestCodes [
	"RFC 7541, appendix B: the byte 22 has the code 3ffffffe, with 30 bits."

	self assert: (codec encode: (Character value: 22) asString) equals: #[ 16rFF 16rFF 16rFF 16rFB ]
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testPaddingOfEightBits [
	"RFC 7541, 5.2: a padding strictly longer than 7 bits is an error."

	self should: [ codec decode: #[ 16rF1 16rE3 16rFF 16rFF ] ] raise: HPACKError.
	self should: [ codec decode: #[ 16rFF ] ] raise: HPACKError
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testPaddingOfZeros [
	"'0' has the code 00000; the other three bits have to be ones."

	self assert: (codec decode: #[ 2r00000111 ]) equals: '0'.
	self should: [ codec decode: #[ 2r00000000 ] ] raise: HPACKError
]

{ #category : 'tests' }
HPACKHuffmanCodecTest >> testRandomStrings [

	| random |
	random := Random seed: 7541.
	500 timesRepeat: [
			| string encoded |
			string := String
				          new: (random nextInteger: 60)
				          streamContents: [ :stream |
				          (random nextInteger: 60) timesRepeat: [ stream nextPut: (Character value: (random nextInteger: 256) - 1) ] ].
			encoded := codec encode: string.
			self assert: (codec encodedSizeOf: string) equals: encoded size.
			self assert: (codec decode: encoded) equals: string ]
]
