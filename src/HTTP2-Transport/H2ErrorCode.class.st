"
I have the numbers that a frame uses to say why a stream or a connection ends (RFC 9113, 7).

	H2ErrorCode cancel.
	H2ErrorCode nameOf: 8
"
Class {
	#name : 'H2ErrorCode',
	#superclass : 'Object',
	#category : 'HTTP2-Transport-Errors',
	#package : 'HTTP2-Transport',
	#tag : 'Errors'
}

{ #category : 'accessing' }
H2ErrorCode class >> cancel [

	^ 8
]

{ #category : 'accessing' }
H2ErrorCode class >> compressionError [

	^ 9
]

{ #category : 'accessing' }
H2ErrorCode class >> connectError [

	^ 10
]

{ #category : 'accessing' }
H2ErrorCode class >> enhanceYourCalm [

	^ 11
]

{ #category : 'accessing' }
H2ErrorCode class >> flowControlError [

	^ 3
]

{ #category : 'accessing' }
H2ErrorCode class >> frameSizeError [

	^ 6
]

{ #category : 'accessing' }
H2ErrorCode class >> http11Required [

	^ 13
]

{ #category : 'accessing' }
H2ErrorCode class >> inadequateSecurity [

	^ 12
]

{ #category : 'accessing' }
H2ErrorCode class >> internalError [

	^ 2
]

{ #category : 'accessing' }
H2ErrorCode class >> nameOf: anInteger [
	"An unknown number is no error (RFC 9113, 7)."

	^ self names at: anInteger + 1 ifAbsent: [ anInteger printString ]
]

{ #category : 'accessing' }
H2ErrorCode class >> names [
	"In the order of their numbers, from 0."

	^ #( 'NO_ERROR' 'PROTOCOL_ERROR' 'INTERNAL_ERROR' 'FLOW_CONTROL_ERROR' 'SETTINGS_TIMEOUT' 'STREAM_CLOSED' 'FRAME_SIZE_ERROR'
	     'REFUSED_STREAM' 'CANCEL' 'COMPRESSION_ERROR' 'CONNECT_ERROR' 'ENHANCE_YOUR_CALM' 'INADEQUATE_SECURITY'
	     'HTTP_1_1_REQUIRED' )
]

{ #category : 'accessing' }
H2ErrorCode class >> noError [

	^ 0
]

{ #category : 'accessing' }
H2ErrorCode class >> protocolError [

	^ 1
]

{ #category : 'accessing' }
H2ErrorCode class >> refusedStream [

	^ 7
]

{ #category : 'accessing' }
H2ErrorCode class >> settingsTimeout [

	^ 4
]

{ #category : 'accessing' }
H2ErrorCode class >> streamClosed [

	^ 5
]
