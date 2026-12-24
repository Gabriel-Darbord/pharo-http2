"
I am one header: a name with a value.

	HPACKHeader name: 'x-tenant' value: 'blue'

Each character of my strings is one byte, as it is sent. Text that is not ASCII has to be encoded before.

A sensitive header is written so that nobody on the way may keep it in a table (RFC 7541, 7.1.3). An intermediary that sends it on has to write it in the same way, so the decoder remembers it.

	HPACKHeader sensitiveName: 'x-api-key' value: 'secret'

I do not print the value of a sensitive header.
"
Class {
	#name : 'HPACKHeader',
	#superclass : 'Object',
	#instVars : [
		'name',
		'value',
		'sensitive'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'instance creation' }
HPACKHeader class >> name: aName value: aValue [

	^ self basicNew initializeName: aName value: aValue sensitive: false
]

{ #category : 'instance creation' }
HPACKHeader class >> sensitiveName: aName value: aValue [
	"The value is a secret: no table may keep it."

	^ self basicNew initializeName: aName value: aValue sensitive: true
]

{ #category : 'comparing' }
HPACKHeader >> = anObject [
	"Two headers are equal when they say the same. Whether one is sensitive tells only how it is sent."

	^ self species = anObject species and: [ name = anObject name and: [ value = anObject value ] ]
]

{ #category : 'converting' }
HPACKHeader >> asAssociation [

	^ name -> value
]

{ #category : 'comparing' }
HPACKHeader >> hash [

	^ name hash bitXor: value hash
]

{ #category : 'initialization' }
HPACKHeader >> initializeName: aName value: aValue sensitive: aBoolean [

	self initialize.
	name := aName.
	value := aValue.
	sensitive := aBoolean
]

{ #category : 'testing' }
HPACKHeader >> isSensitive [

	^ sensitive
]

{ #category : 'accessing' }
HPACKHeader >> name [

	^ name
]

{ #category : 'printing' }
HPACKHeader >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: name;
		nextPutAll: ': ';
		nextPutAll: (sensitive
				 ifTrue: [ '...' ]
				 ifFalse: [ value ]);
		nextPut: $)
]

{ #category : 'accessing' }
HPACKHeader >> size [
	"What I count for in a table and in a list of headers (RFC 7541, 4.1)."

	^ name size + value size + 32
]

{ #category : 'evaluating' }
HPACKHeader >> value [

	^ value
]
