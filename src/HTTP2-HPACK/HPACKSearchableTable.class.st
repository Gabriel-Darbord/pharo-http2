"
I am the dynamic table of an encoder. I also find the index of a header, or of a name, without looking at each entry.

	| table |
	table := HPACKSearchableTable new.
	table add: (HPACKHeader name: 'x-tenant' value: 'blue').
	table indexOf: (HPACKHeader name: 'x-tenant' value: 'blue').
	table indexOfName: 'x-tenant'

The index of a header grows each time another one is added. So I remember which header it was, counted from the first one ever added, and compute the index from that.
"
Class {
	#name : 'HPACKSearchableTable',
	#superclass : 'HPACKDynamicTable',
	#instVars : [
		'added',
		'positions',
		'namePositions'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'private' }
HPACKSearchableTable >> addNewest: aHeader [

	super addNewest: aHeader.
	added := added + 1.
	positions at: aHeader put: added.
	namePositions at: aHeader name put: added
]

{ #category : 'private' }
HPACKSearchableTable >> indexAt: aKey in: aDictionary [

	^ aDictionary at: aKey ifPresent: [ :position | added - position + 1 ] ifAbsent: [ nil ]
]

{ #category : 'accessing' }
HPACKSearchableTable >> indexOf: aHeader [
	"nil when I do not have it."

	^ self indexAt: aHeader in: positions
]

{ #category : 'accessing' }
HPACKSearchableTable >> indexOfName: aString [
	"The newest header with this name, or nil."

	^ self indexAt: aString in: namePositions
]

{ #category : 'initialization' }
HPACKSearchableTable >> initialize [

	super initialize.
	added := 0.
	positions := Dictionary new.
	namePositions := Dictionary new
]

{ #category : 'private' }
HPACKSearchableTable >> removeOldest [
	"A newer header that is equal, or has the same name, keeps its place in the dictionaries."

	| oldest header |
	oldest := added - headers size + 1.
	header := super removeOldest.
	(positions at: header) = oldest ifTrue: [ positions removeKey: header ].
	(namePositions at: header name) = oldest ifTrue: [ namePositions removeKey: header name ].
	^ header
]
