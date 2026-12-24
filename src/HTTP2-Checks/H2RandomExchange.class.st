"
I send random headers, a random body and random trailers to /echo of a server, see H2CheckServer, and compare what comes back.

	exchange := H2RandomExchange client: (H2Client to: 'http://localhost:8080') random: (Random seed: 1) maximumSize: 1000000.
	exchange run.
	exchange outcome

My outcome is #complete, #cancelled when I gave up before the end, or #aborted when I asked the server to give up. After anything else my failure says what was wrong.
"
Class {
	#name : 'H2RandomExchange',
	#superclass : 'Object',
	#instVars : [
		'client',
		'random',
		'body',
		'headers',
		'trailers',
		'abortAfter',
		'outcome',
		'failure'
	],
	#classInstVars : [
		'noise'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2RandomExchange class >> client: anH2Client random: aRandom maximumSize: anInteger [

	^ self new
		  initializeClient: anH2Client random: aRandom maximumSize: anInteger;
		  yourself
]

{ #category : 'accessing' }
H2RandomExchange class >> maximumSize [

	^ 10000000
]

{ #category : 'accessing' }
H2RandomExchange class >> noise [
	"Bytes for all bodies. Its period fits no window."

	^ noise ifNil: [
			  | random block |
			  random := Random seed: 1.
			  block := (1 to: 1048583) collect: [ :each | (random nextInteger: 256) - 1 ] as: ByteArray.
			  noise := ByteArray streamContents: [ :stream | self maximumSize // block size + 2 timesRepeat: [ stream nextPutAll: block ] ] ]
]

{ #category : 'accessing' }
H2RandomExchange >> bodySize [

	^ body size
]

{ #category : 'running' }
H2RandomExchange >> cancel: anH2Exchange [
	"At once, after some time, or in the middle of the answer."

	random next < 0.5
		ifTrue: [ (Delay forMilliseconds: (random nextInteger: 20)) wait ]
		ifFalse: [
				[ anH2Exchange response entity ifNotNil: [ :entity | entity stream next: body size // 2 ] ]
					on: H2StreamEnded
					do: [ :error | abortAfter ifNil: [ error pass ] ] ].
	anH2Exchange cancel.
	^ #cancelled
]

{ #category : 'running' }
H2RandomExchange >> compare: anH2Exchange [

	| response |
	response := anH2Exchange value.
	response code = 200 ifFalse: [ self error: 'The status is ' , response code asString ].
	(response entity ifNil: [ #[  ] ] ifNotNil: [ :entity | entity contents ]) = body ifFalse: [
		self error: 'The body is another one' ].
	self compare: headers with: response headers named: 'header'.
	self compare: trailers with: anH2Exchange trailers named: 'trailer'.
	^ #complete
]

{ #category : 'running' }
H2RandomExchange >> compare: associations with: aZnHeaders named: aString [

	| count |
	count := 0.
	aZnHeaders keysAndValuesDo: [ :name :value | (name beginsWith: 'X-') ifTrue: [ count := count + 1 ] ].
	count = associations size ifFalse: [ self error: 'The number of fields is wrong: ' , aString ].
	associations do: [ :each |
			(aZnHeaders at: each key ifAbsent: [ nil ]) = each value ifFalse: [
					self error: ('Another {1} came for {2}' format: {
								 aString.
								 each }) ] ]
]

{ #category : 'private' }
H2RandomExchange >> entity [
	"In one piece or in several."

	body isEmpty ifTrue: [ ^ nil ].
	^ random next < 0.5
		  ifTrue: [ ZnEntity bytes: body ]
		  ifFalse: [ H2WritingEntity type: ZnMimeType applicationOctetStream writing: [ :out | self writeBodyOn: out ] ]
]

{ #category : 'running' }
H2RandomExchange >> exchange [

	| exchange |
	exchange := client exchangeFor: self request.
	exchange
		trailers: [ trailers ];
		start.
	random next < 0.1 ifTrue: [ ^ self cancel: exchange ].
	^ abortAfter ifNil: [ self compare: exchange ] ifNotNil: [ self waitForAbort: exchange ]
]

{ #category : 'accessing' }
H2RandomExchange >> failure [
	"What was wrong, or nil."

	^ failure
]

{ #category : 'initialization' }
H2RandomExchange >> initializeClient: anH2Client random: aRandom maximumSize: anInteger [

	self initialize.
	client := anH2Client.
	random := aRandom.
	body := self randomBody: anInteger.
	headers := self randomFields: 10.
	trailers := random next < 0.5
		            ifTrue: [ self randomFields: 3 ]
		            ifFalse: [ #(  ) ].
	random next < 0.05 ifTrue: [ abortAfter := random nextInteger: body size + 1 ]
]

{ #category : 'accessing' }
H2RandomExchange >> outcome [

	^ outcome
]

{ #category : 'random' }
H2RandomExchange >> randomBody: maximumSize [
	"As many small ones as large ones: each size is as likely as its double. One of twenty can have any size."

	| size start |
	random next < 0.1 ifTrue: [ ^ #[  ] ].
	size := random next < 0.05
		        ifTrue: [ random nextInteger: maximumSize ]
		        ifFalse: [ (maximumSize ln * random next) exp rounded ].
	start := random nextInteger: 1048583.
	^ self class noise copyFrom: start to: start + size - 1
]

{ #category : 'random' }
H2RandomExchange >> randomFields: maximumCount [
	"The number makes each name another one, for Zinc keeps one of two equal headers."

	^ (1 to: (random nextInteger: maximumCount + 1) - 1) collect: [ :index |
			  ('x-{1}-{2}' format: {
					   index.
					   (self randomText: 'abcdefghijklmnopqrstuvwxyz0123456789' size: 20) })
			  -> (self randomText: self valueCharacters size: 3000) ]
]

{ #category : 'random' }
H2RandomExchange >> randomText: characters size: maximumSize [

	| size |
	size := (maximumSize ln * random next) exp rounded.
	^ (1 to: size) collect: [ :each | characters at: (random nextInteger: characters size) ] as: String
]

{ #category : 'private' }
H2RandomExchange >> request [
	"The header Trailer says that some will come (RFC 9110, 6.6.2)."

	| request |
	request := client request: #POST path: '/echo'.
	self entity ifNotNil: [ :entity | request entity: entity ].
	headers do: [ :each | request headers at: each key put: each value ].
	trailers ifNotEmpty: [ request headers at: 'Trailer' put: (', ' join: (trailers collect: [ :each | each key ])) ].
	abortAfter ifNotNil: [ request headers at: 'X-Abort-After' put: abortAfter asString ].
	^ request
]

{ #category : 'running' }
H2RandomExchange >> run [

	[ outcome := self exchange ]
		on: Error
		do: [ :error | failure := error description ]
]

{ #category : 'random' }
H2RandomExchange >> valueCharacters [
	"Those of ASCII that can be seen."

	^ (33 to: 126) collect: [ :each | each asCharacter ] as: String
]

{ #category : 'running' }
H2RandomExchange >> waitForAbort: anH2Exchange [

	[ anH2Exchange value ]
		on: H2StreamEnded
		do: [ :error | ^ #aborted ].
	self error: 'The server did not abort'
]

{ #category : 'private' }
H2RandomExchange >> writeBodyOn: aStream [

	| start |
	start := 1.
	[ start <= body size ] whileTrue: [
			| count |
			count := (random nextInteger: 100000) min: body size - start + 1.
			aStream next: count putAll: body startingAt: start.
			random next < 0.5 ifTrue: [ aStream flush ].
			start := start + count ]
]
