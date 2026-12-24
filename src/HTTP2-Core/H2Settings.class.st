"
I am what one side of a connection has said in its SETTINGS frames (RFC 9113, 6.5.2), or the first values where it has said nothing.

	| settings |
	settings := H2Settings new.
	settings at: H2Settings initialWindowSize put: 1000.
	settings initialWindowSize

My class has the numbers of the settings.
"
Class {
	#name : 'H2Settings',
	#superclass : 'Object',
	#instVars : [
		'values'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
H2Settings class >> enablePush [

	^ 2
]

{ #category : 'accessing' }
H2Settings class >> firstWindowSize [
	"The size of each window until SETTINGS says something else, and always the first size of the window of the connection (RFC 9113, 6.9.2)."

	^ 65535
]

{ #category : 'accessing' }
H2Settings class >> headerTableSize [

	^ 1
]

{ #category : 'accessing' }
H2Settings class >> initialWindowSize [

	^ 4
]

{ #category : 'accessing' }
H2Settings class >> largestWindowSize [

	^ 16r7FFFFFFF
]

{ #category : 'accessing' }
H2Settings class >> maximumFrameSize [

	^ 5
]

{ #category : 'accessing' }
H2Settings class >> maximumHeaderListSize [

	^ 6
]

{ #category : 'accessing' }
H2Settings class >> maximumStreams [

	^ 3
]

{ #category : 'accessing' }
H2Settings class >> nameOf: anInteger [

	^ self names at: anInteger ifAbsent: [ anInteger printString ]
]

{ #category : 'accessing' }
H2Settings class >> names [

	^ #( 'HEADER_TABLE_SIZE' 'ENABLE_PUSH' 'MAX_CONCURRENT_STREAMS' 'INITIAL_WINDOW_SIZE' 'MAX_FRAME_SIZE' 'MAX_HEADER_LIST_SIZE' )
]

{ #category : 'accessing' }
H2Settings >> at: aNumber put: aValue [
	"Signals H2ConnectionError when the value is not allowed. A setting that I do not know is ignored (RFC 9113, 6.5.2)."

	self check: aNumber value: aValue.
	(aNumber between: 1 and: self class names size) ifTrue: [ values at: aNumber put: aValue ]
]

{ #category : 'private' }
H2Settings >> check: aNumber value: aValue [

	(aNumber = self class enablePush and: [ aValue > 1 ]) ifTrue: [ H2ConnectionError protocolError: 'ENABLE_PUSH is 0 or 1' ].
	(aNumber = self class initialWindowSize and: [ aValue > self class largestWindowSize ]) ifTrue: [
		H2ConnectionError signalCode: H2ErrorCode flowControlError text: 'INITIAL_WINDOW_SIZE is too large' ].
	(aNumber = self class maximumFrameSize and: [ (aValue between: 16384 and: 16777215) not ]) ifTrue: [
		H2ConnectionError protocolError: 'MAX_FRAME_SIZE is out of its bounds' ]
]

{ #category : 'accessing' }
H2Settings >> headerTableSize [

	^ values at: self class headerTableSize
]

{ #category : 'accessing' }
H2Settings >> initialWindowSize [

	^ values at: self class initialWindowSize
]

{ #category : 'initialization' }
H2Settings >> initialize [

	super initialize.
	values := Dictionary new.
	values
		at: self class headerTableSize put: 4096;
		at: self class enablePush put: 1;
		at: self class initialWindowSize put: self class firstWindowSize;
		at: self class maximumFrameSize put: 16384
]

{ #category : 'accessing' }
H2Settings >> isPushEnabled [

	^ (values at: self class enablePush) = 1
]

{ #category : 'accessing' }
H2Settings >> maximumHeaderListSize [
	"nil when the other side sets no limit."

	^ values at: self class maximumHeaderListSize ifAbsent: [ nil ]
]

{ #category : 'accessing' }
H2Settings >> maximumStreams [
	"nil when the other side sets no limit."

	^ values at: self class maximumStreams ifAbsent: [ nil ]
]

{ #category : 'printing' }
H2Settings >> printOn: aStream [

	super printOn: aStream.
	aStream nextPut: $(.
	values associations
		sort: [ :one :other | one key <= other key ];
		do: [ :each | aStream << (self class nameOf: each key) << '=' << each value asString ] separatedBy: [ aStream space ].
	aStream nextPut: $)
]
