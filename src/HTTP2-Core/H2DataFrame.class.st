"
I carry a piece of a body (RFC 9113, 6.1). I am the only frame that counts for flow control, with my padding.

	H2DataFrame streamId: 1 bytes: 'Hello' utf8Encoded endStream: true
"
Class {
	#name : 'H2DataFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'bytes',
		'paddingSize'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2DataFrame class >> streamId: anInteger bytes: aByteArray endStream: aBoolean [

	^ self new
		  streamId: anInteger;
		  flags: (aBoolean
				   ifTrue: [ 1 ]
				   ifFalse: [ 0 ]);
		  bytes: aByteArray;
		  yourself
]

{ #category : 'accessing' }
H2DataFrame class >> typeCode [

	^ 0
]

{ #category : 'accessing' }
H2DataFrame class >> typeName [

	^ 'DATA'
]

{ #category : 'accessing' }
H2DataFrame >> bytes [
	"The piece of the body, without the padding."

	^ bytes
]

{ #category : 'accessing' }
H2DataFrame >> bytes: aByteArray [

	bytes := aByteArray
]

{ #category : 'initialization' }
H2DataFrame >> initialize [

	super initialize.
	paddingSize := 0
]

{ #category : 'testing' }
H2DataFrame >> isEndOfStream [

	^ self hasFlag: 1
]

{ #category : 'printing' }
H2DataFrame >> logContentOn: aStream for: aFrameLog [

	aFrameLog showBody: bytes on: aStream
]

{ #category : 'accessing' }
H2DataFrame >> paddingSize [
	"With the byte that says it."

	^ paddingSize
]

{ #category : 'accessing' }
H2DataFrame >> payloadSize [
	"What I count for in flow control: the padding too, with the byte that says its size (RFC 9113, 6.9.1)."

	^ bytes size + paddingSize
]

{ #category : 'reading' }
H2DataFrame >> readPayload: aByteArray [

	| padding |
	(self hasFlag: 16r8) ifFalse: [ ^ bytes := aByteArray ].
	padding := self paddingSizeIn: aByteArray.
	bytes := aByteArray copyFrom: 2 to: aByteArray size - padding.
	paddingSize := padding + 1
]

{ #category : 'dispatching' }
H2DataFrame >> receivedBy: aConnection [

	aConnection receiveData: self
]

{ #category : 'writing' }
H2DataFrame >> writePayloadOn: aBuffer [
	"This library writes no padding."

	aBuffer nextPutAll: bytes
]
