"
I test how the messages of Zinc become headers and bodies of HTTP/2, and back.
"
Class {
	#name : 'H2ZincTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'helpers' }
H2ZincTest >> headersOf: aZnRequest [

	^ (H2MessageWriter request: aZnRequest scheme: 'https') headers collect: [ :each | each asAssociation ]
]

{ #category : 'helpers' }
H2ZincTest >> headersOfResponse: aZnResponse [

	^ (H2MessageWriter response: aZnResponse) headers collect: [ :each | each asAssociation ]
]

{ #category : 'helpers' }
H2ZincTest >> requestFrom: associations [

	^ (H2RequestHeaders from: (associations collect: [ :each | HPACKHeader name: each key value: each value ])) asZnRequest
]

{ #category : 'helpers' }
H2ZincTest >> responseFrom: associations [

	^ (H2ResponseHeaders from: (associations collect: [ :each | HPACKHeader name: each key value: each value ])) asZnResponse
]

{ #category : 'tests - requests' }
H2ZincTest >> testConnectionHeadersAreDropped [
	"RFC 9113, 8.2.2, and what the header Connection names."

	| request names |
	request := ZnRequest get: 'https://example.com/'.
	request headers
		at: 'Connection' put: 'keep-alive, X-Hop';
		at: 'Keep-Alive' put: '5';
		at: 'X-Hop' put: '1';
		at: 'Upgrade' put: 'h2c';
		at: 'Transfer-Encoding' put: 'chunked'.
	names := (self headersOf: request) collect: [ :each | each key ].
	self assertCollection: names includesAll: #( 'accept' 'user-agent' ).
	#( 'connection' 'keep-alive' 'x-hop' 'upgrade' 'transfer-encoding' 'host' ) do: [ :each | self deny: (names includes: each) ]
]

{ #category : 'tests - requests' }
H2ZincTest >> testHeadersThatConnectionNames [
	"There can be several Connection headers, and a tab between two names (RFC 9110, 5.6.3 and 7.6.1)."

	| request response names |
	request := ZnRequest get: 'https://example.com/'.
	response := ZnResponse ok: (ZnEntity text: 'Hello').
	{
		request.
		response } do: [ :message |
			message headers
				at: 'Connection' add: 'keep-alive,' , String tab , 'X-First';
				at: 'connection' add: 'X-Second' , String tab , ', x-third';
				at: 'X-First' put: '1';
				at: 'X-Second' put: '2';
				at: 'X-Third' put: '3';
				at: 'X-End' put: '4' ].
	{
		(self headersOf: request).
		(self headersOfResponse: response) } do: [ :headers |
			names := headers collect: [ :each | each key ] thenSelect: [ :each | each beginsWith: 'x-' ].
			self assert: names equals: #( 'x-end' ) ]
]

{ #category : 'tests - responses' }
H2ZincTest >> testLineBreakInHeader [

	| response |
	response := ZnResponse ok: (ZnEntity text: '').
	response headers at: 'X-One' put: ('a{1}Set-Cookie: b=2' format: { String crlf }).
	self should: [ (H2MessageWriter response: response) headers ] raise: H2MalformedMessage
]

{ #category : 'tests - requests' }
H2ZincTest >> testReadRequest [

	| request |
	request := self requestFrom: {
			           (':method' -> 'GET').
			           (':scheme' -> 'https').
			           (':authority' -> 'example.com').
			           (':path' -> '/a%20b?q=1').
			           ('cookie' -> 'a=1').
			           ('cookie' -> 'b=2') }.
	self assert: request method equals: 'GET'.
	self assert: request uri firstPathSegment equals: 'a b'.
	self assert: (request uri queryAt: 'q') equals: '1'.
	self assert: (request headers at: 'Host') equals: 'example.com'.
	self assert: (request headers at: 'Cookie') equals: 'a=1; b=2'
]

{ #category : 'tests - requests' }
H2ZincTest >> testRequest [

	| request |
	request := ZnRequest get: 'https://example.com:8443/a%20b?q=1#part'.
	request headers
		removeKey: 'User-Agent';
		removeKey: 'Accept';
		at: 'X-One' put: '1'.
	self assert: (self headersOf: request) asArray equals: {
			(':method' -> 'GET').
			(':scheme' -> 'https').
			(':authority' -> 'example.com:8443').
			(':path' -> '/a%20b?q=1').
			('x-one' -> '1') }
]

{ #category : 'tests - responses' }
H2ZincTest >> testResponse [

	| headers |
	headers := self headersOfResponse: (ZnResponse ok: (ZnEntity text: 'Hello')).
	self assert: headers first equals: ':status' -> '200'.
	self assertCollection: headers includesAll: {
			('content-type' -> 'text/plain;charset=utf-8').
			('content-length' -> '5') }
]

{ #category : 'tests - requests' }
H2ZincTest >> testSecretsAreNeverIndexed [

	| request sensitive |
	request := ZnRequest get: 'https://example.com/'.
	request setBasicAuthenticationUsername: 'joe' password: 'secret'.
	request headers
		at: 'Cookie' put: 'id=1';
		at: 'X-One' put: '1'.
	sensitive := (H2MessageWriter request: request scheme: 'https') headers select: [ :each | each isSensitive ].
	self assertCollection: (sensitive collect: [ :each | each name ]) hasSameElements: #( 'authorization' 'cookie' )
]

{ #category : 'tests - responses' }
H2ZincTest >> testSeveralCookies [

	| response |
	response := self responseFrom: {
			            (':status' -> '404').
			            ('set-cookie' -> 'a=1').
			            ('set-cookie' -> 'b=2') }.
	self assert: response code equals: 404.
	self assert: (response headers at: 'Set-Cookie') asArray equals: #( 'a=1' 'b=2' )
]

{ #category : 'tests - requests' }
H2ZincTest >> testStarPath [

	self
		assert:
		((self headersOf: (ZnRequest method: #OPTIONS url: 'https://example.com/*')) detect: [ :each | each key = ':path' ]) value
		equals: '*'
]

{ #category : 'tests - responses' }
H2ZincTest >> testUnknownLength [
	"Zinc would write Content-Length: nil."

	| response |
	response := ZnResponse ok: (H2WritingEntity type: ZnMimeType textPlain writing: [ :out |  ]).
	(self headersOfResponse: response) do: [ :each | self deny: each key equals: 'content-length' ]
]
