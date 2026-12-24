"
I am a body that a block writes, piece by piece, while the message is on its way.

	ZnResponse ok: (H2WritingEntity type: 'text/event-stream' writing: [ :out |
		3 timesRepeat: [
			out nextPutAll: 'data: hello' utf8Encoded; nextPutAll: #[ 10 10 ]; flush.
			1 second wait ] ])

The block gets a binary write stream. #flush sends what was written so far. The body ends when the block does. Its length is not known before.

I can be written once, so a request with me is not sent a second time on its own.
"
Class {
	#name : 'H2WritingEntity',
	#superclass : 'ZnEntity',
	#instVars : [
		'block'
	],
	#category : 'HTTP2-Core-Zinc',
	#package : 'HTTP2-Core',
	#tag : 'Zinc'
}

{ #category : 'testing' }
H2WritingEntity class >> designatedMimeType [
	"Any."

	^ nil
]

{ #category : 'testing' }
H2WritingEntity class >> matches: aMimeType [
	"No body that comes in becomes one of me."

	^ false
]

{ #category : 'instance creation' }
H2WritingEntity class >> type: aMimeType writing: aBlock [

	^ (self type: aMimeType)
		  block: aBlock;
		  yourself
]

{ #category : 'accessing' }
H2WritingEntity >> block: aBlock [

	block := aBlock
]

{ #category : 'accessing' }
H2WritingEntity >> contents [
	"nil, for what I shall write is not known yet."

	^ nil
]

{ #category : 'testing' }
H2WritingEntity >> isEmpty [

	^ false
]

{ #category : 'initialization' }
H2WritingEntity >> readFrom: aStream [

	self shouldNotImplement
]

{ #category : 'writing' }
H2WritingEntity >> writeOn: aStream [

	block value: aStream
]
