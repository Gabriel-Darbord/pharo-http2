"
I test HPACKDecoder with the examples of RFC 7541, appendix C, and with blocks that are wrong.
"
Class {
	#name : 'HPACKDecoderTest',
	#superclass : 'TestCase',
	#instVars : [
		'decoder'
	],
	#category : 'HTTP2-HPACK-Tests',
	#package : 'HTTP2-HPACK-Tests'
}

{ #category : 'asserting' }
HPACKDecoderTest >> assert: aHexString decodesTo: pairs [

	self assert: ((decoder decode: (ByteArray readHexFrom: aHexString)) collect: [ :each | each asAssociation ]) equals: pairs
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> assertRequests: hexStrings [

	self assert: hexStrings first decodesTo: {
			(':method' -> 'GET').
			(':scheme' -> 'http').
			(':path' -> '/').
			(':authority' -> 'www.example.com') }.
	self assertTable: { (':authority' -> 'www.example.com') } size: 57.
	self assert: hexStrings second decodesTo: {
			(':method' -> 'GET').
			(':scheme' -> 'http').
			(':path' -> '/').
			(':authority' -> 'www.example.com').
			('cache-control' -> 'no-cache') }.
	self
		assertTable: {
				('cache-control' -> 'no-cache').
				(':authority' -> 'www.example.com') }
		size: 110.
	self assert: hexStrings third decodesTo: {
			(':method' -> 'GET').
			(':scheme' -> 'https').
			(':path' -> '/index.html').
			(':authority' -> 'www.example.com').
			('custom-key' -> 'custom-value') }.
	self
		assertTable: {
				('custom-key' -> 'custom-value').
				('cache-control' -> 'no-cache').
				(':authority' -> 'www.example.com') }
		size: 164
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> assertResponses: hexStrings [
	"The table holds 256 bytes, so headers leave it."

	| cookie date |
	cookie := 'foo=ASDJKHQKBZXOQWEOPIUAXQWEOIU; max-age=3600; version=1'.
	date := 'Mon, 21 Oct 2013 20:13:21 GMT'.
	decoder table maximumSize: 256.
	self assert: hexStrings first decodesTo: {
			(':status' -> '302').
			('cache-control' -> 'private').
			('date' -> date).
			('location' -> 'https://www.example.com') }.
	self assert: hexStrings second decodesTo: {
			(':status' -> '307').
			('cache-control' -> 'private').
			('date' -> date).
			('location' -> 'https://www.example.com') }.
	self
		assertTable: {
				(':status' -> '307').
				('location' -> 'https://www.example.com').
				('date' -> date).
				('cache-control' -> 'private') }
		size: 222.
	date := 'Mon, 21 Oct 2013 20:13:22 GMT'.
	self assert: hexStrings third decodesTo: {
			(':status' -> '200').
			('cache-control' -> 'private').
			('date' -> date).
			('location' -> 'https://www.example.com').
			('content-encoding' -> 'gzip').
			('set-cookie' -> cookie) }.
	self
		assertTable: {
				('set-cookie' -> cookie).
				('content-encoding' -> 'gzip').
				('date' -> date) }
		size: 215
]

{ #category : 'asserting' }
HPACKDecoderTest >> assertTable: associations size: anInteger [

	self assert: (decoder table headers collect: [ :each | each asAssociation ] as: Array) equals: associations.
	self assert: decoder table size equals: anInteger
]

{ #category : 'asserting' }
HPACKDecoderTest >> denyDecoding: aByteArray because: aString [

	self
		should: [ decoder decode: aByteArray ]
		raise: HPACKError
		whoseDescriptionIncludes: aString
		description: aString
]

{ #category : 'running' }
HPACKDecoderTest >> setUp [

	super setUp.
	decoder := HPACKDecoder new
]

{ #category : 'tests' }
HPACKDecoderTest >> testEmptyBlock [

	self assert: '' decodesTo: #(  )
]

{ #category : 'tests - wrong blocks' }
HPACKDecoderTest >> testEveryCutBlockFails [
	"Each beginning of the block is an error, except when the cut is between two headers."

	| block |
	block := ByteArray readHexFrom: '408825a849e95ba97d7f8925a849e95bb8e8b4bf'.
	1 to: block size - 1 do: [ :size | self should: [ HPACKDecoder new decode: (block first: size) ] raise: HPACKError ]
]

{ #category : 'tests - wrong blocks' }
HPACKDecoderTest >> testIndexAfterTables [

	self denyDecoding: #[ 16rBE ] because: 'no entry with this index'
]

{ #category : 'tests - wrong blocks' }
HPACKDecoderTest >> testIndexZero [

	self denyDecoding: #[ 16r80 ] because: 'index 0'
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testIndexed [
	"RFC 7541, C.2.4"

	self assert: '82' decodesTo: { (':method' -> 'GET') }
]

{ #category : 'tests - limits' }
HPACKDecoderTest >> testListBombIsNotKept [
	"One byte stands for a header of 4,000 bytes, very often."

	| block |
	block := HPACKEncoder new
		         tableSizeLimit: 4096;
		         encode: { (HPACKHeader name: 'x' value: (String new: 2900 withAll: $~)) }.
	decoder maximumListSize: 65536.
	decoder decode: block.
	self should: [ decoder decode: (ByteArray new: 100000 withAll: 16rBE) ] raise: HPACKListTooLarge
]

{ #category : 'tests - limits' }
HPACKDecoderTest >> testListTooLarge [
	"The table still learns the headers of a list that is refused."

	decoder maximumListSize: 80.
	self assert: '400a637573746f6d2d6b65790d637573746f6d2d686561646572' decodesTo: { ('custom-key' -> 'custom-header') }.
	self should: [ decoder decode: (ByteArray readHexFrom: 'be5a04677a6970') ] raise: HPACKListTooLarge.
	self assert: 'be' decodesTo: { ('content-encoding' -> 'gzip') }
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testLiteralNeverIndexed [
	"RFC 7541, C.2.3"

	| header |
	header := (decoder decode: (ByteArray readHexFrom: '100870617373776f726406736563726574')) first.
	self assert: header asAssociation equals: 'password' -> 'secret'.
	self assert: header isSensitive.
	self assertTable: #(  ) size: 0
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testLiteralWithIndexing [
	"RFC 7541, C.2.1"

	self assert: '400a637573746f6d2d6b65790d637573746f6d2d686561646572' decodesTo: { ('custom-key' -> 'custom-header') }.
	self assertTable: { ('custom-key' -> 'custom-header') } size: 55
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testLiteralWithoutIndexing [
	"RFC 7541, C.2.2"

	self assert: '040c2f73616d706c652f70617468' decodesTo: { (':path' -> '/sample/path') }.
	self assertTable: #(  ) size: 0
]

{ #category : 'tests - wrong blocks' }
HPACKDecoderTest >> testLongInteger [

	self denyDecoding: #[ 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 16r01 ] because: 'too long'
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testRequests [
	"RFC 7541, C.3"

	self assertRequests:
		#( '828684410f7777772e6578616d706c652e636f6d' '828684be58086e6f2d6361636865' '828785bf400a637573746f6d2d6b65790c637573746f6d2d76616c7565' )
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testRequestsWithHuffman [
	"RFC 7541, C.4"

	self assertRequests:
		#( '828684418cf1e3c2e5f23a6ba0ab90f4ff' '828684be5886a8eb10649cbf' '828785bf408825a849e95ba97d7f8925a849e95bb8e8b4bf' )
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testResponses [
	"RFC 7541, C.5"

	self assertResponses:
		#( '4803333032580770726976617465611d4d6f6e2c203231204f637420323031332032303a31333a323120474d546e1768747470733a2f2f7777772e6578616d706c652e636f6d'
		   '4803333037c1c0bf' '88c1611d4d6f6e2c203231204f637420323031332032303a31333a323220474d54c05a04677a69707738666f6f3d4153444a4b48514b425a584f5157454f50495541585157454f49553b206d61782d6167653d333630303b2076657273696f6e3d31' )
]

{ #category : 'tests - RFC examples' }
HPACKDecoderTest >> testResponsesWithHuffman [
	"RFC 7541, C.6"

	self assertResponses:
		#( '488264025885aec3771a4b6196d07abe941054d444a8200595040b8166e082a62d1bff6e919d29ad171863c78f0b97c8e9ae82ae43d3'
		   '4883640effc1c0bf' '88c16196d07abe941054d444a8200595040b8166e084a62d1bffc05a839bd9ab77ad94e7821dd7f2e6c7b335dfdfcd5b3960d5af27087f3672c1ab270fb5291f9587316065c003ed4ee5b1063d5007' )
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testSmallerTableConfirmed [

	decoder maximumTableSize: 100.
	self assert: '3f4582' decodesTo: { (':method' -> 'GET') }.
	self assert: '82' decodesTo: { (':method' -> 'GET') }.
	self assert: decoder table maximumSize equals: 100
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testSmallerTableMustBeConfirmed [

	decoder maximumTableSize: 100.
	self denyDecoding: #[ 16r82 ] because: 'smaller table size'
]

{ #category : 'tests - wrong blocks' }
HPACKDecoderTest >> testStringAfterEnd [

	self denyDecoding: #[ 16r00 16r7F 16rFF 16rFF 16rFF 16rFF 16r07 16r61 ] because: 'after the end'
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testTableSizeUpdate [

	decoder decode: (ByteArray readHexFrom: '400a637573746f6d2d6b65790d637573746f6d2d686561646572').
	decoder decode: #[ 16r20 ].
	self assertTable: #(  ) size: 0.
	self assert: decoder table maximumSize equals: 0
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testTableSizeUpdateAfterHeader [

	self denyDecoding: #[ 16r82 16r20 ] because: 'after the first header'
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testTableSizeUpdateOverLimit [

	self denyDecoding: #[ 16r3F 16rE2 16r1F ] because: 'larger table than was allowed'
]

{ #category : 'tests - table size' }
HPACKDecoderTest >> testTwoTableSizeUpdates [

	decoder decode: #[ 16r20 16r3F 16r21 16r82 ].
	self assert: decoder table maximumSize equals: 64
]
