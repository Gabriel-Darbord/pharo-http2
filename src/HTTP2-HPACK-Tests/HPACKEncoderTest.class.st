"
I test HPACKEncoder: the bytes it writes where RFC 7541 has an example, and that HPACKDecoder reads the rest.
"
Class {
	#name : 'HPACKEncoderTest',
	#superclass : 'TestCase',
	#instVars : [
		'encoder',
		'decoder'
	],
	#category : 'HTTP2-HPACK-Tests',
	#package : 'HTTP2-HPACK-Tests'
}

{ #category : 'asserting' }
HPACKEncoderTest >> assertRoundTrip: associations [

	self assert: ((decoder decode: (self encode: associations)) collect: [ :each | each asAssociation ]) equals: associations.
	self assert: encoder table headers equals: decoder table headers
]

{ #category : 'private' }
HPACKEncoderTest >> encode: associations [

	^ encoder encode: (associations collect: [ :each | HPACKHeader name: each key value: each value ])
]

{ #category : 'running' }
HPACKEncoderTest >> setUp [

	super setUp.
	encoder := HPACKEncoder new.
	decoder := HPACKDecoder new
]

{ #category : 'tests' }
HPACKEncoderTest >> testChangingHeadersStayOut [

	self assertRoundTrip: {
			(':path' -> '/items/1').
			('content-length' -> '42') }.
	self assertEmpty: encoder table headers
]

{ #category : 'tests' }
HPACKEncoderTest >> testExampleOfRFC [
	"RFC 7541, C.4"

	self
		assert: (self encode: {
					 (':method' -> 'GET').
					 (':scheme' -> 'http').
					 (':path' -> '/').
					 (':authority' -> 'www.example.com') }) hex
		equals: '828684418cf1e3c2e5f23a6ba0ab90f4ff'.
	self
		assert: (self encode: {
					 (':method' -> 'GET').
					 (':scheme' -> 'http').
					 (':path' -> '/').
					 (':authority' -> 'www.example.com').
					 ('cache-control' -> 'no-cache') }) hex
		equals: '828684be5886a8eb10649cbf'
]

{ #category : 'tests' }
HPACKEncoderTest >> testLargeHeaderStaysOut [

	self assertRoundTrip: {
			('x-tenant' -> 'blue').
			('x-large' -> (String new: 5000 withAll: $a)) }.
	self assert: encoder table count equals: 1
]

{ #category : 'tests' }
HPACKEncoderTest >> testLargerTable [

	decoder maximumTableSize: 65536.
	encoder tableSizeLimit: 65536.
	encoder maximumTableSize: 65536.
	self assertRoundTrip: { ('x-large' -> (String new: 5000 withAll: $a)) }.
	self assert: encoder table count equals: 1
]

{ #category : 'tests' }
HPACKEncoderTest >> testLargerTableIsNotUsed [

	encoder maximumTableSize: 1000000.
	self assert: encoder table maximumSize equals: 4096.
	self assert: (self encode: #(  )) equals: #[  ]
]

{ #category : 'tests' }
HPACKEncoderTest >> testRandomHeaders [
	"Both tables stay the same while headers come again, leave, and the size changes."

	| random |
	random := Random seed: 7541.
	300 timesRepeat: [
			(random nextInteger: 10) = 1 ifTrue: [
					| size |
					size := random nextInteger: 4096.
					encoder maximumTableSize: size.
					decoder maximumTableSize: size ].
			self assertRoundTrip: ((1 to: (random nextInteger: 20)) collect: [ :each |
						 'x-' , (random nextInteger: 30) printString
						 -> (String new: (random nextInteger: 100) withAll: (Character value: (random nextInteger: 256) - 1)) ]) ]
]

{ #category : 'tests' }
HPACKEncoderTest >> testSecondTimeIsShort [

	self assertRoundTrip: { ('x-tenant' -> 'blue') }.
	self assert: (self encode: { ('x-tenant' -> 'blue') }) equals: #[ 16rBE ]
]

{ #category : 'tests' }
HPACKEncoderTest >> testSensitiveHeaders [

	| headers |
	headers := {
		           (HPACKHeader sensitiveName: 'x-key' value: 'abc123').
		           (HPACKHeader name: 'authorization' value: 'Basic abc').
		           (HPACKHeader name: 'proxy-authorization' value: 'Basic abc').
		           (HPACKHeader name: 'set-cookie' value: 'id=1').
		           (HPACKHeader name: 'cookie' value: 'id=1') }.
	(decoder decode: (encoder encode: headers)) do: [ :each | self assert: each isSensitive ].
	self assertEmpty: encoder table headers
]

{ #category : 'tests' }
HPACKEncoderTest >> testTableSizeChange [

	self assertRoundTrip: { ('x-tenant' -> 'blue') }.
	encoder maximumTableSize: 100.
	decoder maximumTableSize: 100.
	self assertRoundTrip: { ('x-tenant' -> 'blue') }.
	self assert: decoder table maximumSize equals: 100
]

{ #category : 'tests' }
HPACKEncoderTest >> testTableSizeDownAndUp [
	"RFC 7541, 4.2: the smallest size is said first, then the last one."

	self assertRoundTrip: { ('x-tenant' -> 'blue') }.
	encoder
		maximumTableSize: 0;
		maximumTableSize: 4096.
	self assert: ((self encode: #(  )) first: 2) equals: #[ 16r20 16r3F ].
	self assertEmpty: encoder table headers
]

{ #category : 'tests' }
HPACKEncoderTest >> testWideCharacter [

	self should: [ self encode: { ('x-name' -> (String with: (Character value: 8364))) } ] raise: HPACKError
]
