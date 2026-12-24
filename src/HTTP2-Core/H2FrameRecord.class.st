"
I am one line of the history of a connection: which frame went over it, when, and in which direction. I have no header and no piece of a body.

	H2FrameRecord sent: (H2ResetFrame streamId: 1 code: H2ErrorCode cancel)

Each connection keeps the last ones of me, see H2Connection>>#recentFrames.
"
Class {
	#name : 'H2FrameRecord',
	#superclass : 'Object',
	#instVars : [
		'isSent',
		'time',
		'typeName',
		'streamId',
		'size',
		'flags',
		'isEndOfStream',
		'detail'
	],
	#category : 'HTTP2-Core-Log',
	#package : 'HTTP2-Core',
	#tag : 'Log'
}

{ #category : 'instance creation' }
H2FrameRecord class >> received: aFrame [

	^ self basicNew initializeFrame: aFrame isSent: false
]

{ #category : 'instance creation' }
H2FrameRecord class >> refusedType: typeCode flags: anInteger streamId: aStreamId size: count [
	"A frame that came and was so wrong that it could not be read."

	^ self basicNew
		  initializeRefusedType: typeCode
		  flags: anInteger
		  streamId: aStreamId
		  size: count
]

{ #category : 'instance creation' }
H2FrameRecord class >> sent: aFrame [

	^ self basicNew initializeFrame: aFrame isSent: true
]

{ #category : 'accessing' }
H2FrameRecord >> detail [
	"What the frame says beside its size, such as the name of an error, or nil."

	^ detail
]

{ #category : 'accessing' }
H2FrameRecord >> directionName [

	^ isSent
		  ifTrue: [ 'sent' ]
		  ifFalse: [ 'received' ]
]

{ #category : 'accessing' }
H2FrameRecord >> flags [

	^ flags
]

{ #category : 'initialization' }
H2FrameRecord >> initialize [

	super initialize.
	time := DateAndTime now
]

{ #category : 'initialization' }
H2FrameRecord >> initializeFrame: aFrame isSent: aBoolean [
	"The frame itself is not kept, for it can hold a body."

	self initialize.
	isSent := aBoolean.
	typeName := aFrame typeName.
	streamId := aFrame streamId.
	size := aFrame payloadSize.
	flags := aFrame flags.
	isEndOfStream := aFrame isEndOfStream.
	detail := aFrame detail
]

{ #category : 'initialization' }
H2FrameRecord >> initializeRefusedType: typeCode flags: anInteger streamId: aStreamId size: count [

	self initialize.
	isSent := false.
	typeName := H2Frame typeNameOf: typeCode.
	streamId := aStreamId.
	size := count.
	flags := anInteger.
	isEndOfStream := false.
	detail := 'refused'
]

{ #category : 'testing' }
H2FrameRecord >> isEndOfStream [

	^ isEndOfStream
]

{ #category : 'testing' }
H2FrameRecord >> isSent [

	^ isSent
]

{ #category : 'accessing' }
H2FrameRecord >> moreText [
	"What there is to say beside the size. Often nothing."

	| parts |
	parts := OrderedCollection new.
	isEndOfStream ifTrue: [ parts add: 'end of stream' ].
	detail ifNotNil: [ parts add: detail asString ].
	^ ', ' join: parts
]

{ #category : 'printing' }
H2FrameRecord >> printOn: aStream [

	aStream
		<< (isSent
				 ifTrue: [ '-> ' ]
				 ifFalse: [ '<- ' ]);
		<< typeName.
	streamId = 0 ifFalse: [ aStream << ' stream ' << streamId asString ].
	aStream << ', ' << size asString << ' bytes'.
	self moreText ifNotEmpty: [ :text | aStream << ', ' << text ]
]

{ #category : 'accessing' }
H2FrameRecord >> size [
	"The bytes of the payload."

	^ size
]

{ #category : 'accessing' }
H2FrameRecord >> streamId [

	^ streamId
]

{ #category : 'accessing' }
H2FrameRecord >> time [

	^ time
]

{ #category : 'accessing' }
H2FrameRecord >> typeName [

	^ typeName
]
