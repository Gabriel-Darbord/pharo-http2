"
I write one line for each frame of a connection, to find out what goes wrong.

	client := H2Client to: 'https://example.com'.
	client log: H2FrameLog onTranscript.
	client get: '/'

	10:05:00.884674 client 1 -> HEADERS stream 1, 38 bytes, end of stream

An arrow to the right is a frame that this side has sent. I show no header and no body, for they can hold passwords and what people wrote. Who needs them asks for them:

	H2FrameLog onTranscript showHeaders; showBodies

A header that must never be indexed (RFC 7541, 7.1.3) keeps its value for itself even then.

Any stream of characters will do for #on:, such as a file. The connection waits while I write.
"
Class {
	#name : 'H2FrameLog',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'mutex',
		'showsHeaders',
		'showsBodies'
	],
	#category : 'HTTP2-Core-Log',
	#package : 'HTTP2-Core',
	#tag : 'Log'
}

{ #category : 'instance creation' }
H2FrameLog class >> on: aStream [

	^ self basicNew initializeStream: aStream
]

{ #category : 'instance creation' }
H2FrameLog class >> onTranscript [

	^ self on: Transcript
]

{ #category : 'logging' }
H2FrameLog >> connection: aConnection received: aFrame [

	self connection: aConnection record: (H2FrameRecord received: aFrame) of: aFrame
]

{ #category : 'private' }
H2FrameLog >> connection: aConnection record: aRecord of: aFrame [

	| text |
	text := String streamContents: [ :out |
			        aRecord time asTime print24: true showSeconds: true on: out.
			        out << ' ' << aConnection name << ' '.
			        aRecord printOn: out.
			        out cr.
			        aFrame logContentOn: out for: self ].
	mutex critical: [
			stream
				nextPutAll: text;
				flush ]
]

{ #category : 'logging' }
H2FrameLog >> connection: aConnection sent: aFrame [

	self connection: aConnection record: (H2FrameRecord sent: aFrame) of: aFrame
]

{ #category : 'initialization' }
H2FrameLog >> initialize [

	super initialize.
	mutex := Mutex new.
	showsHeaders := showsBodies := false
]

{ #category : 'initialization' }
H2FrameLog >> initializeStream: aStream [

	self initialize.
	stream := aStream
]

{ #category : 'configuration' }
H2FrameLog >> showBodies [
	"They can hold anything."

	showsBodies := true
]

{ #category : 'private' }
H2FrameLog >> showBody: aByteArray on: aStream [

	(showsBodies and: [ aByteArray isNotEmpty ]) ifFalse: [ ^ self ].
	aStream
		tab;
		nextPutAll: (ZnUTF8Encoder new
				 beLenient;
				 decodeBytes: aByteArray);
		cr
]

{ #category : 'configuration' }
H2FrameLog >> showHeaders [
	"They can hold passwords."

	showsHeaders := true
]

{ #category : 'private' }
H2FrameLog >> showHeaders: headers on: aStream [

	showsHeaders ifFalse: [ ^ self ].
	headers do: [ :each |
			aStream
				tab;
				nextPutAll: each name;
				nextPutAll: ': ';
				nextPutAll: (each isSensitive
						 ifTrue: [ '(hidden)' ]
						 ifFalse: [ each value ]);
				cr ]
]
