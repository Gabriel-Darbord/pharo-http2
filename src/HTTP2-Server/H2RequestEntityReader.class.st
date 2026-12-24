"
I read the whole body of a request for a server. The room of the stream grows with the bytes that I keep. A compressed body stays packed until all of it has come, and only then counts with its unpacked size.

	(H2RequestEntityReader on: stream)
		maximumSize: 1000000;
		readInto: request

I signal ZnEntityTooLarge for a body above my size, and H2NoRoom when the requests of the server hold too much already.
"
Class {
	#name : 'H2RequestEntityReader',
	#superclass : 'H2EntityReader',
	#instVars : [
		'maximumSize'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'private' }
H2RequestEntityReader >> keep: aReadStream noting: aBlock [
	"All of the stream, as another one. The block gets the size of each piece before it is kept."

	| body |
	body := H2KeptBody new.
	[ aReadStream atEnd ] whileFalse: [
			| piece count |
			piece := ByteArray new: ZnUtils streamingBufferSize.
			count := aReadStream readInto: piece startingAt: 1 count: piece size.
			body size + count > maximumSize ifTrue: [ ZnEntityTooLarge signal ].
			aBlock value: count.
			body add: (count = piece size
					 ifTrue: [ piece ]
					 ifFalse: [ piece first: count ]) ].
	^ H2BodyReadStream on: body
]

{ #category : 'accessing' }
H2RequestEntityReader >> maximumSize: anInteger [

	maximumSize := anInteger
]

{ #category : 'private' }
H2RequestEntityReader >> readerFor: aZnMessage [
	"Zinc gets a body that is here and unpacked already. A compressed one stays as it is until all of it has come. Else a few bytes could take much room for as long as the client likes."

	| reader headers packed |
	reader := super readerFor: aZnMessage.
	(aZnMessage headers hasContentLength and: [ aZnMessage headers contentLength > maximumSize ]) ifTrue: [
		ZnEntityTooLarge signal ].
	reader isGzipped ifFalse: [
			^ reader
				  stream: (self keep: reader stream noting: [ :count |  ]);
				  yourself ].
	packed := self keep: reader stream noting: [ :count |  ].
	headers := aZnMessage headers copy.
	headers
		removeKey: 'Content-Encoding';
		clearContentLength.
	^ reader
		  headers: headers;
		  stream: (self keep: (GZipReadStream on: packed) noting: [ :count | stream countUnpacked: count ]);
		  yourself
]
