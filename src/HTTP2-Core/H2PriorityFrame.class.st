"
I said which streams were more urgent, in the first version of HTTP/2. RFC 9113, 5.3.2 has taken that away: I am checked, and then ignored.
"
Class {
	#name : 'H2PriorityFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'dependency',
		'weight'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
H2PriorityFrame class >> typeCode [

	^ 2
]

{ #category : 'accessing' }
H2PriorityFrame class >> typeName [

	^ 'PRIORITY'
]

{ #category : 'testing' }
H2PriorityFrame >> dependsOnItself [
	"The priorities mean nothing any more, except that this one is an error (RFC 7540, 5.3.1)."

	^ (dependency bitAnd: 16r7FFFFFFF) = streamId
]

{ #category : 'accessing' }
H2PriorityFrame >> payloadSize [

	^ 5
]

{ #category : 'reading' }
H2PriorityFrame >> readPayload: aByteArray [

	aByteArray size = 5 ifFalse: [
		H2StreamError signalCode: H2ErrorCode frameSizeError text: 'PRIORITY has a wrong size' streamId: streamId ].
	dependency := self uint32At: 1 in: aByteArray.
	weight := aByteArray at: 5
]

{ #category : 'dispatching' }
H2PriorityFrame >> receivedBy: aConnection [

	aConnection receivePriority: self
]

{ #category : 'writing' }
H2PriorityFrame >> writePayloadOn: aBuffer [

	aBuffer
		uint32: dependency;
		uint8: weight
]
