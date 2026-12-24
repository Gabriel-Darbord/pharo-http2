"
I remember the last streams that ended on a connection, and what to do with a frame that still comes for one of them (RFC 9113, 5.1).

	| closed |
	closed := H2ClosedStreams new.
	closed remember: 1.
	closed remember: 3 window: 10.
	closed isIgnored: 3.
	closed take: 11 from: 3

A frame is ignored when this side has reset the stream, for the other side may not know it yet. It can still send as many bytes as the window of the stream had left, and not more. I forget the oldest streams, so that a long connection does not fill the memory.
"
Class {
	#name : 'H2ClosedStreams',
	#superclass : 'Object',
	#instVars : [
		'identifiers',
		'windows'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
H2ClosedStreams >> capacity [

	^ 500
]

{ #category : 'accessing' }
H2ClosedStreams >> growWindows: anInteger [

	windows associationsDo: [ :each | each value ifNotNil: [ :window | each value: window + anInteger ] ]
]

{ #category : 'testing' }
H2ClosedStreams >> includes: anInteger [

	^ windows includesKey: anInteger
]

{ #category : 'initialization' }
H2ClosedStreams >> initialize [

	super initialize.
	windows := Dictionary new.
	identifiers := OrderedCollection new
]

{ #category : 'testing' }
H2ClosedStreams >> isIgnored: anInteger [
	"Whether a frame for this stream may come late, and means nothing."

	^ (windows at: anInteger ifAbsent: [ nil ]) isNotNil
]

{ #category : 'accessing' }
H2ClosedStreams >> remember: anInteger [
	"Both sides were done with this stream."

	self remember: anInteger window: nil
]

{ #category : 'accessing' }
H2ClosedStreams >> remember: anInteger window: aWindow [
	"This side has reset the stream. The other one may still send as many bytes as its window had left."

	(windows includesKey: anInteger) ifFalse: [ identifiers addLast: anInteger ].
	windows at: anInteger put: aWindow.
	identifiers size > self capacity ifTrue: [ windows removeKey: identifiers removeFirst ]
]

{ #category : 'accessing' }
H2ClosedStreams >> take: count from: anInteger [
	"Answers whether so many bytes still fit in the window of the stream that this side has reset. None always fit, even when the window is negative."

	| rest |
	rest := (windows at: anInteger) - count.
	windows at: anInteger put: rest.
	^ count = 0 or: [ rest >= 0 ]
]
