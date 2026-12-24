"
I give a message of Zinc its body, which comes on an H2Stream.

	response := stream answer asZnResponse.
	(H2EntityReader on: stream) readInto: response.
	response contents

#readInto: waits for all of it, and keeps the limit that Zinc has for an entity (#maximumEntitySize). #streamInto: does not wait: the message gets a ZnStreamingEntity, and who reads it waits.
"
Class {
	#name : 'H2EntityReader',
	#superclass : 'Object',
	#instVars : [
		'stream'
	],
	#category : 'HTTP2-Core-Zinc',
	#package : 'HTTP2-Core',
	#tag : 'Zinc'
}

{ #category : 'instance creation' }
H2EntityReader class >> on: anH2Stream [

	^ self basicNew initializeStream: anH2Stream
]

{ #category : 'initialization' }
H2EntityReader >> initializeStream: anH2Stream [

	self initialize.
	stream := anH2Stream
]

{ #category : 'reading' }
H2EntityReader >> readInto: aZnMessage [
	"Waits for the end of the stream, also when all bytes are here: the trailers come after them."

	stream atEnd ifTrue: [ ^ self ].
	self set: (self readerFor: aZnMessage) readEntity in: aZnMessage.
	stream atEnd
]

{ #category : 'private' }
H2EntityReader >> readerFor: aZnMessage [

	^ ZnEntityReader new
		  headers: aZnMessage headers;
		  stream: (H2BodyReadStream on: stream);
		  allowReadingUpToEnd;
		  yourself
]

{ #category : 'private' }
H2EntityReader >> set: anEntity in: aZnMessage [
	"Zinc would write nil for a length that nobody knows."

	| isLengthKnown |
	anEntity ifNil: [ ^ self ].
	isLengthKnown := aZnMessage headers hasContentLength or: [ anEntity hasContentLength ].
	aZnMessage entity: anEntity.
	isLengthKnown ifFalse: [ aZnMessage headers clearContentLength ]
]

{ #category : 'reading' }
H2EntityReader >> streamInto: aZnMessage [

	stream isWithoutBody ifTrue: [ ^ self ].
	self
		set: ((self readerFor: aZnMessage)
				 streaming;
				 readEntity)
		in: aZnMessage
]
