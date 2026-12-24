"
I test the static and the dynamic tables of HPACK.
"
Class {
	#name : 'HPACKTableTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-HPACK-Tests',
	#package : 'HTTP2-HPACK-Tests'
}

{ #category : 'tests' }
HPACKTableTest >> testLargeHeaderEmptiesTable [

	| table |
	table := HPACKDynamicTable new maximumSize: 70.
	table add: (HPACKHeader name: 'a' value: '1').
	table add: (HPACKHeader name: 'b' value: (String new: 100 withAll: $x)).
	self assert: table count equals: 0.
	self assertEmpty: table headers
]

{ #category : 'tests' }
HPACKTableTest >> testOldestLeaves [

	| table |
	table := HPACKDynamicTable new maximumSize: 70.
	table add: (HPACKHeader name: 'a' value: '1').
	table add: (HPACKHeader name: 'b' value: '2').
	self assert: table size equals: 68.
	table add: (HPACKHeader name: 'c' value: '3').
	self assert: (table headers collect: [ :each | each name ] as: Array) equals: #( 'c' 'b' )
]

{ #category : 'tests' }
HPACKTableTest >> testSearch [

	| table |
	table := HPACKSearchableTable new.
	table add: (HPACKHeader name: 'a' value: '1').
	table add: (HPACKHeader name: 'a' value: '2').
	table add: (HPACKHeader name: 'b' value: '3').
	self assert: (table indexOf: (HPACKHeader name: 'a' value: '1')) equals: 3.
	self assert: (table indexOfName: 'a') equals: 2.
	self assert: (table indexOfName: 'b') equals: 1.
	self assert: (table indexOf: (HPACKHeader name: 'b' value: '1')) isNil
]

{ #category : 'tests' }
HPACKTableTest >> testSearchFindsWhatIsThere [
	"The indexes agree with the headers while old ones leave, equal ones included."

	| table random |
	random := Random seed: 7541.
	table := HPACKSearchableTable new maximumSize: 340.
	500 timesRepeat: [
			| header |
			table add: (HPACKHeader name: (random nextInteger: 5) printString value: (random nextInteger: 5) printString).
			header := HPACKHeader name: (random nextInteger: 5) printString value: (random nextInteger: 5) printString.
			self assert: ((table indexOf: header) ifNil: [ 0 ]) equals: (table headers indexOf: header).
			self
				assert: ((table indexOfName: header name) ifNil: [ 0 ])
				equals: (table headers findFirst: [ :each | each name = header name ]) ]
]

{ #category : 'tests' }
HPACKTableTest >> testSensitiveValueIsNotPrinted [

	self deny: ((HPACKHeader sensitiveName: 'x-key' value: 'abc123') printString includesSubstring: 'abc123')
]

{ #category : 'tests' }
HPACKTableTest >> testStaticTable [

	| table |
	table := HPACKStaticTable default.
	self assert: table count equals: 61.
	self assert: (table headerAt: 1) asAssociation equals: ':authority' -> ''.
	self assert: (table headerAt: 61) asAssociation equals: 'www-authenticate' -> ''.
	self assert: (table indexOf: (HPACKHeader name: ':status' value: '404')) equals: 13.
	self assert: (table indexOfName: ':status') equals: 8.
	self assert: (table indexOfName: 'x-none') isNil
]
