"
I am the table of recent headers that both sides of a connection keep, the newest first (RFC 7541, 2.3.2). When a new header does not fit, the oldest ones leave.

	| table |
	table := HPACKDynamicTable new.
	table add: (HPACKHeader name: 'x-tenant' value: 'blue').
	table headerAt: 1

My size is counted in bytes: each header counts for its name, its value and 32 more.
"
Class {
	#name : 'HPACKDynamicTable',
	#superclass : 'Object',
	#instVars : [
		'headers',
		'size',
		'maximumSize'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'accessing' }
HPACKDynamicTable class >> defaultMaximumSize [
	"What both sides start with (RFC 9113, 6.5.2)."

	^ 4096
]

{ #category : 'adding' }
HPACKDynamicTable >> add: aHeader [
	"Answers the header. One that is larger than the whole table empties it, and that is no error (RFC 7541, 4.4)."

	self makeRoomFor: aHeader size.
	size + aHeader size <= maximumSize ifTrue: [ self addNewest: aHeader ].
	^ aHeader
]

{ #category : 'private' }
HPACKDynamicTable >> addNewest: aHeader [

	headers addFirst: aHeader.
	size := size + aHeader size
]

{ #category : 'accessing' }
HPACKDynamicTable >> count [

	^ headers size
]

{ #category : 'accessing' }
HPACKDynamicTable >> headerAt: anInteger [
	"1 is the newest."

	^ headers at: anInteger ifAbsent: [ HPACKError signal: 'The header table has no entry with this index' ]
]

{ #category : 'accessing' }
HPACKDynamicTable >> headers [
	"The newest first."

	^ headers
]

{ #category : 'initialization' }
HPACKDynamicTable >> initialize [

	super initialize.
	headers := OrderedCollection new.
	size := 0.
	maximumSize := self class defaultMaximumSize
]

{ #category : 'private' }
HPACKDynamicTable >> makeRoomFor: anInteger [

	[ size + anInteger > maximumSize and: [ headers isNotEmpty ] ] whileTrue: [ self removeOldest ]
]

{ #category : 'accessing' }
HPACKDynamicTable >> maximumSize [

	^ maximumSize
]

{ #category : 'accessing' }
HPACKDynamicTable >> maximumSize: anInteger [

	maximumSize := anInteger.
	self makeRoomFor: 0
]

{ #category : 'private' }
HPACKDynamicTable >> removeOldest [
	"Answers the header that left."

	| header |
	header := headers removeLast.
	size := size - header size.
	^ header
]

{ #category : 'accessing' }
HPACKDynamicTable >> size [
	"In bytes. #count answers how many headers I have."

	^ size
]
