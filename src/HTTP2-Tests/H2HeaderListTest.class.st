"
I test which headers a request, an answer and trailers can have.
"
Class {
	#name : 'H2HeaderListTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'helpers' }
H2HeaderListTest >> denyField: anAssociation [

	self should: [ self requestWith: { anAssociation } ] raise: H2MalformedMessage
]

{ #category : 'helpers' }
H2HeaderListTest >> denyRequest: associations [

	self should: [ self list: associations as: H2RequestHeaders ] raise: H2MalformedMessage
]

{ #category : 'helpers' }
H2HeaderListTest >> list: associations as: aClass [

	^ aClass from: (associations collect: [ :each | HPACKHeader name: each key value: each value ])
]

{ #category : 'helpers' }
H2HeaderListTest >> requestWith: associations [

	^ self
		  list: {
				  (':method' -> 'GET').
				  (':scheme' -> 'https').
				  (':authority' -> 'example.com').
				  (':path' -> '/items?id=1') } , associations
		  as: H2RequestHeaders
]

{ #category : 'tests' }
H2HeaderListTest >> testConnect [

	| request |
	request := self
		           list: {
				           (':method' -> 'CONNECT').
				           (':authority' -> 'example.com:443') }
		           as: H2RequestHeaders.
	self assert: request isConnect.
	self denyRequest: {
			(':method' -> 'CONNECT').
			(':authority' -> 'example.com:443').
			(':path' -> '/') }
]

{ #category : 'tests' }
H2HeaderListTest >> testContentLength [

	self assert: (self requestWith: { ('content-length' -> '12') }) contentLength equals: 12.
	self
		assert: (self requestWith: {
					 ('content-length' -> '12').
					 ('content-length' -> '12') }) contentLength
		equals: 12.
	#( '' '-1' '+1' '1 2' '12345678901234567890' ) do: [ :each | self denyField: 'content-length' -> each ].
	self
		should: [
				self requestWith: {
						('content-length' -> '12').
						('content-length' -> '13') } ]
		raise: H2MalformedMessage
]

{ #category : 'tests' }
H2HeaderListTest >> testHeadersOfTheConnection [

	H2HeaderList connectionHeaderNames do: [ :each | self denyField: each -> 'close' ].
	self denyField: 'te' -> 'gzip'.
	self assert: (self requestWith: { ('te' -> 'trailers') }) fields size equals: 1
]

{ #category : 'tests' }
H2HeaderListTest >> testHostInsteadOfAuthority [

	| request |
	request := self
		           list: {
				           (':method' -> 'GET').
				           (':scheme' -> 'http').
				           (':path' -> '/').
				           ('host' -> 'example.com') }
		           as: H2RequestHeaders.
	self assert: request authority equals: 'example.com'
]

{ #category : 'tests' }
H2HeaderListTest >> testMissingPseudoHeaders [

	| all |
	all := {
		       (':method' -> 'GET').
		       (':scheme' -> 'https').
		       (':authority' -> 'example.com').
		       (':path' -> '/') }.
	self assert: (self list: all as: H2RequestHeaders) path equals: '/'.
	all do: [ :each | self denyRequest: (all copyWithout: each) ]
]

{ #category : 'tests' }
H2HeaderListTest >> testOptionsForTheWholeServer [

	| request |
	request := self
		           list: {
				           (':method' -> 'OPTIONS').
				           (':scheme' -> 'https').
				           (':authority' -> 'example.com').
				           (':path' -> '*') }
		           as: H2RequestHeaders.
	self assert: request path equals: '*'
]

{ #category : 'tests' }
H2HeaderListTest >> testRequest [

	| request |
	request := self requestWith: { ('accept' -> '*/*') }.
	self assert: request method equals: 'GET'.
	self assert: request scheme equals: 'https'.
	self assert: request authority equals: 'example.com'.
	self assert: request path equals: '/items?id=1'.
	self assert: (request at: 'accept' ifAbsent: [ nil ]) equals: '*/*'.
	self assert: request contentLength isNil.
	self assert: request headers size equals: 5
]

{ #category : 'tests' }
H2HeaderListTest >> testResponse [

	self assert: (self list: { (':status' -> '404') } as: H2ResponseHeaders) status equals: 404.
	self assert: (self list: { (':status' -> '103') } as: H2ResponseHeaders) isInterim.
	#( '101' '20' '2000' '099' 'abc' '' ) do: [ :each |
		self should: [ self list: { (':status' -> each) } as: H2ResponseHeaders ] raise: H2MalformedMessage ].
	self should: [ self list: #(  ) as: H2ResponseHeaders ] raise: H2MalformedMessage
]

{ #category : 'tests' }
H2HeaderListTest >> testTrailers [

	self assert: (self list: { ('sum' -> '1') } as: H2Trailers) fields size equals: 1.
	self should: [ self list: { (':status' -> '200') } as: H2Trailers ] raise: H2MalformedMessage
]

{ #category : 'tests' }
H2HeaderListTest >> testWrongNames [

	{
		''.
		'Accept'.
		'with space'.
		'with:colon'.
		('caf' , (String with: (Character value: 233))) } do: [ :each | self denyField: each -> 'value' ]
]

{ #category : 'tests' }
H2HeaderListTest >> testWrongPseudoHeaders [

	self denyField: ':method' -> 'GET'.
	self denyField: ':status' -> '200'.
	self denyRequest: {
			(':method' -> 'GET').
			(':scheme' -> 'https').
			(':authority' -> 'example.com').
			(':path' -> '') }.
	self denyRequest: {
			(':method' -> 'GET').
			(':scheme' -> 'https').
			(':authority' -> 'someone@example.com').
			(':path' -> '/') }
]

{ #category : 'tests' }
H2HeaderListTest >> testWrongValues [

	#( 0 10 13 ) do: [ :each | self denyField: 'name' -> ('a{1}b' format: { (Character value: each) }) ].
	#( ' first' 'last ' ) do: [ :each | self denyField: 'name' -> each ]
]
