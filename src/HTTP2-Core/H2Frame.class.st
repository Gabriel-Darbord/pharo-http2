"
I am one frame of HTTP/2 (RFC 9113, 4). All that goes over a connection is cut into frames, and each says which stream it belongs to. Stream 0 is the connection itself.

	| buffer |
	buffer := H2Buffer new.
	(H2WindowUpdateFrame streamId: 1 increment: 1000) writeOn: buffer.
	buffer contents

A frame that has been read tells the connection what it is, with #receivedBy:. My subclasses check what can be checked without knowing the connection: the size, the number of the stream, the values.
"
Class {
	#name : 'H2Frame',
	#superclass : 'Object',
	#instVars : [
		'streamId',
		'flags'
	],
	#classInstVars : [
		'frameClasses'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
H2Frame class >> classFor: aTypeCode [

	frameClasses ifNil: [
			frameClasses := {
				                H2DataFrame.
				                H2HeadersFrame.
				                H2PriorityFrame.
				                H2ResetFrame.
				                H2SettingsFrame.
				                H2PushPromiseFrame.
				                H2PingFrame.
				                H2GoAwayFrame.
				                H2WindowUpdateFrame.
				                H2ContinuationFrame } ].
	^ frameClasses at: aTypeCode + 1 ifAbsent: [ H2UnknownFrame ]
]

{ #category : 'accessing' }
H2Frame class >> headerSize [
	"The bytes before the payload: its size, the type, the flags and the stream."

	^ 9
]

{ #category : 'accessing' }
H2Frame class >> maximumSize [
	"The largest payload that every peer accepts, and the largest one that this library sends or accepts (RFC 9113, 4.2)."

	^ 16384
]

{ #category : 'instance creation' }
H2Frame class >> type: aTypeCode flags: anInteger streamId: aStreamId payload: aByteArray [
	"A frame that was read. Signals H2ConnectionError or H2StreamError when it is wrong."

	| frame |
	frame := (self classFor: aTypeCode) new.
	frame
		typeCode: aTypeCode;
		streamId: aStreamId;
		flags: anInteger;
		checkStreamId;
		readPayload: aByteArray.
	^ frame
]

{ #category : 'accessing' }
H2Frame class >> typeCode [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
H2Frame class >> typeName [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
H2Frame class >> typeNameOf: aTypeCode [

	^ (self classFor: aTypeCode) new
		  typeCode: aTypeCode;
		  typeName
]

{ #category : 'reading' }
H2Frame >> checkNoStreamId [

	streamId = 0 ifFalse: [ H2ConnectionError protocolError: self typeName , ' on a stream' ]
]

{ #category : 'reading' }
H2Frame >> checkSizeOf: aByteArray is: anInteger [

	aByteArray size = anInteger ifFalse: [ H2ConnectionError frameSizeError: self typeName , ' has a wrong size' ]
]

{ #category : 'reading' }
H2Frame >> checkStreamId [
	"Most frames belong to a stream."

	streamId = 0 ifTrue: [ H2ConnectionError protocolError: self typeName , ' without a stream' ]
]

{ #category : 'printing' }
H2Frame >> describeOn: aStream [

	aStream << self typeName << ' stream ' << streamId asString << ', ' << self payloadSize asString << ' bytes'.
	self detail ifNotNil: [ :detail | aStream << ', ' << detail asString ]
]

{ #category : 'accessing' }
H2Frame >> detail [
	"What a log says of me beside my size, or nil. Never a header or a piece of a body."

	^ nil
]

{ #category : 'accessing' }
H2Frame >> flags [

	^ flags
]

{ #category : 'accessing' }
H2Frame >> flags: anInteger [

	flags := anInteger
]

{ #category : 'testing' }
H2Frame >> hasFlag: aMask [

	^ (flags bitAnd: aMask) ~= 0
]

{ #category : 'initialization' }
H2Frame >> initialize [

	super initialize.
	streamId := flags := 0
]

{ #category : 'testing' }
H2Frame >> isContinuation [

	^ false
]

{ #category : 'testing' }
H2Frame >> isEndOfStream [
	"Whether the sender sends nothing more on this stream."

	^ false
]

{ #category : 'testing' }
H2Frame >> isSettings [

	^ false
]

{ #category : 'testing' }
H2Frame >> isStartOfBlock [
	"Whether CONTINUATION frames have to follow."

	^ false
]

{ #category : 'printing' }
H2Frame >> logContentOn: aStream for: aFrameLog [
	"What a log shows only when somebody has asked for it."

	
]

{ #category : 'reading' }
H2Frame >> paddingSizeIn: aByteArray [
	"The first byte of a padded frame says how many bytes at its end mean nothing (RFC 9113, 6.1)."

	(self hasFlag: 16r8) ifFalse: [ ^ 0 ].
	aByteArray ifEmpty: [ H2ConnectionError frameSizeError: self typeName , ' is too short' ].
	aByteArray first < aByteArray size ifFalse: [ H2ConnectionError protocolError: self typeName , ' has more padding than bytes' ].
	^ aByteArray first
]

{ #category : 'accessing' }
H2Frame >> payloadSize [

	^ self subclassResponsibility
]

{ #category : 'printing' }
H2Frame >> printOn: aStream [

	super printOn: aStream.
	aStream nextPut: $(.
	self describeOn: aStream.
	aStream nextPut: $)
]

{ #category : 'reading' }
H2Frame >> readPayload: aByteArray [

	self subclassResponsibility
]

{ #category : 'dispatching' }
H2Frame >> receivedBy: aConnection [

	self subclassResponsibility
]

{ #category : 'accessing' }
H2Frame >> streamId [

	^ streamId
]

{ #category : 'accessing' }
H2Frame >> streamId: anInteger [

	streamId := anInteger
]

{ #category : 'accessing' }
H2Frame >> typeCode [

	^ self class typeCode
]

{ #category : 'accessing' }
H2Frame >> typeCode: anInteger [
	"My class knows it, except for the frames that RFC 9113 does not have."

	
]

{ #category : 'accessing' }
H2Frame >> typeName [

	^ self class typeName
]

{ #category : 'reading' }
H2Frame >> uint16At: anInteger in: aByteArray [

	^ ((aByteArray at: anInteger) bitShift: 8) + (aByteArray at: anInteger + 1)
]

{ #category : 'reading' }
H2Frame >> uint31At: anInteger in: aByteArray [
	"The first bit is reserved, and means nothing."

	^ (self uint32At: anInteger in: aByteArray) bitAnd: 16r7FFFFFFF
]

{ #category : 'reading' }
H2Frame >> uint32At: anInteger in: aByteArray [

	^ ((self uint16At: anInteger in: aByteArray) bitShift: 16) + (self uint16At: anInteger + 2 in: aByteArray)
]

{ #category : 'writing' }
H2Frame >> writeHeaderOn: aBuffer size: size type: aTypeCode flags: anInteger [

	aBuffer
		uint24: size;
		uint8: aTypeCode;
		uint8: anInteger;
		uint32: streamId
]

{ #category : 'writing' }
H2Frame >> writeOn: aBuffer [

	self
		writeHeaderOn: aBuffer
		size: self payloadSize
		type: self typeCode
		flags: flags.
	self writePayloadOn: aBuffer
]

{ #category : 'writing' }
H2Frame >> writePayloadOn: aBuffer [

	self subclassResponsibility
]
