"
I remember the last streams that ended on a connection, and what to do with a frame that still comes for one of them (RFC 9113, 5.1).

	| closed |
	closed := H2ClosedStreams new.
	closed remember: 1 ignoring: true.
	closed isIgnored: 1

A frame is ignored when this side has reset the stream, for the other side may not know it yet. I forget the oldest streams, so that a long connection does not fill the memory.
"
Class {
	#name : 'H2ClosedStreams',
	#superclass : 'Object',
	#instVars : [
		'ignored',
		'identifiers'
	],
	#category : 'HTTP2-Core-Connection',
	#package : 'HTTP2-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
H2ClosedStreams >> capacity [

	^ 500
]

{ #category : 'testing' }
H2ClosedStreams >> includes: anInteger [

	^ ignored includesKey: anInteger
]

{ #category : 'initialization' }
H2ClosedStreams >> initialize [

	super initialize.
	ignored := Dictionary new.
	identifiers := OrderedCollection new
]

{ #category : 'testing' }
H2ClosedStreams >> isIgnored: anInteger [
	"Whether a frame for this stream may come late, and means nothing."

	^ ignored at: anInteger ifAbsent: [ false ]
]

{ #category : 'adding' }
H2ClosedStreams >> remember: anInteger ignoring: aBoolean [

	(ignored includesKey: anInteger) ifFalse: [ identifiers addLast: anInteger ].
	ignored at: anInteger put: aBoolean.
	identifiers size > self capacity ifTrue: [ ignored removeKey: identifiers removeFirst ]
]
