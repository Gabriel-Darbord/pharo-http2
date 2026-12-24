"
I am the other side of a connection, one that does only what a test says, right or wrong.

	peer := H2RawPeer on: transport.
	peer
		sendClientPreface;
		send: (H2SettingsFrame entries: #(  ));
		sendHeaders: { ':method' -> 'GET'. ':scheme' -> 'http'. ':authority' -> 'localhost'. ':path' -> '/' } on: 1 endStream: true.
	peer next: H2HeadersFrame

When nothing comes for some seconds I signal an H2TransportError, so a test cannot hang.
"
Class {
	#name : 'H2RawPeer',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'reader',
		'encoder',
		'decoder',
		'patience',
		'waitingSince'
	],
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'instance creation' }
H2RawPeer class >> on: aTransport [

	^ self basicNew initializeTransport: aTransport
]

{ #category : 'closing' }
H2RawPeer >> close [

	transport destroy
]

{ #category : 'sending' }
H2RawPeer >> encode: associations [

	^ encoder encode: (associations collect: [ :each | HPACKHeader name: each key value: each value ])
]

{ #category : 'accessing' }
H2RawPeer >> encoder [

	^ encoder
]

{ #category : 'receiving' }
H2RawPeer >> headersIn: aFrame [

	^ (decoder decode: aFrame block) collect: [ :each | each asAssociation ]
]

{ #category : 'initialization' }
H2RawPeer >> initializeTransport: aTransport [

	self initialize.
	transport := aTransport.
	reader := H2FrameReader connection: self transport: aTransport limits: H2Limits new.
	encoder := HPACKEncoder new.
	decoder := HPACKDecoder new.
	patience := 5000
]

{ #category : 'receiving' }
H2RawPeer >> next [

	waitingSince := Time millisecondClockValue.
	^ reader next
]

{ #category : 'receiving' }
H2RawPeer >> next: aFrameClass [
	"The next frame of this class. The others before it are dropped."

	| frame |
	[ (frame := self next) class = aFrameClass ] whileFalse.
	^ frame
]

{ #category : 'receiving' }
H2RawPeer >> nextBodyOn: streamId [
	"The bytes of all DATA frames until the end of the stream. I open the windows again."

	^ ByteArray streamContents: [ :stream |
			  | frame |
			  [
				  frame := self next: H2DataFrame.
				  frame streamId = streamId ifTrue: [ stream nextPutAll: frame bytes ].
				  frame bytes ifNotEmpty: [ self openWindowsAfter: frame ].
				  frame streamId = streamId and: [ frame isEndOfStream ] ] whileFalse ]
]

{ #category : 'receiving' }
H2RawPeer >> nextHeaders [
	"The next headers as associations."

	^ self headersIn: (self next: H2HeadersFrame)
]

{ #category : 'receiving' }
H2RawPeer >> noteRefusedType: typeCode flags: flags streamId: streamId size: size [
	"My reader says it."

	
]

{ #category : 'receiving' }
H2RawPeer >> openWindowsAfter: aFrame [
	"The other side can have ended the connection after its last frame."

	[
		self send: (H2WindowUpdateFrame streamId: 0 increment: aFrame payloadSize).
		aFrame isEndOfStream ifFalse: [ self send: (H2WindowUpdateFrame streamId: aFrame streamId increment: aFrame payloadSize) ] ]
		on: H2TransportError
		do: [ ]
]

{ #category : 'accessing' }
H2RawPeer >> patience: milliseconds [

	patience := milliseconds
]

{ #category : 'sending' }
H2RawPeer >> send: aFrame [

	| buffer |
	buffer := H2Buffer new.
	aFrame writeOn: buffer.
	self sendBytes: buffer contents
]

{ #category : 'sending' }
H2RawPeer >> sendBytes: aByteArray [

	transport send: aByteArray count: aByteArray size within: 5
]

{ #category : 'sending' }
H2RawPeer >> sendClientPreface [

	self sendBytes: H2Connection preface
]

{ #category : 'sending' }
H2RawPeer >> sendData: aByteArray on: streamId endStream: aBoolean [

	self send: (H2DataFrame streamId: streamId bytes: aByteArray endStream: aBoolean)
]

{ #category : 'sending' }
H2RawPeer >> sendHeaders: associations on: streamId endStream: aBoolean [

	self send: (H2HeadersFrame streamId: streamId block: (self encode: associations) endStream: aBoolean)
]

{ #category : 'sending' }
H2RawPeer >> sendSettings: associations [

	self send: (H2SettingsFrame entries: associations)
]

{ #category : 'sending' }
H2RawPeer >> sendType: typeCode flags: flags stream: streamId payload: aByteArray [
	"Any frame, however wrong it is."

	self
		sendType: typeCode
		flags: flags
		stream: streamId
		size: aByteArray size
		payload: aByteArray
]

{ #category : 'sending' }
H2RawPeer >> sendType: typeCode flags: flags stream: streamId size: size payload: aByteArray [

	| buffer |
	buffer := H2Buffer new.
	buffer
		uint24: size;
		uint8: typeCode;
		uint8: flags;
		uint32: streamId;
		nextPutAll: aByteArray.
	self sendBytes: buffer contents
]

{ #category : 'receiving' }
H2RawPeer >> skipClientPreface [

	waitingSince := Time millisecondClockValue.
	reader skipPreface: H2Connection preface
]

{ #category : 'accessing' }
H2RawPeer >> transport [

	^ transport
]

{ #category : 'receiving' }
H2RawPeer >> waitForEnd [
	"Answers whether the other side closes the connection. What it still says is dropped."

	^ [ [ self next ] repeat ]
		  on: H2TransportError
		  do: [ transport isOpen not ]
]

{ #category : 'receiving' }
H2RawPeer >> waitForInput [
	"My reader asks for it."

	(Time millisecondsSince: waitingSince) > patience ifTrue: [ H2TransportError signal: 'Nothing came' ].
	transport waitForInput: 20
]
