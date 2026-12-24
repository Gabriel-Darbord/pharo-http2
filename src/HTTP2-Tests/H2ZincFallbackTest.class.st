"
I test what a client does with a server that only knows HTTP/1.1, an H2HTTP11Server.
"
Class {
	#name : 'H2ZincFallbackTest',
	#superclass : 'H2TLSTestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2ZincFallbackTest >> contextAnswering: aSymbol version: anInteger [

	^ H2TestTLSContext certificate: certificate answering: aSymbol newestVersion: anInteger
]

{ #category : 'helpers' }
H2ZincFallbackTest >> serveWith: aContextOrNil [

	server ifNotNil: [ server stop ].
	server := H2HTTP11Server
		          context: aContextOrNil
		          handler: [ :request |
		          ZnResponse ok: (request entity ifNil: [ ZnEntity text: ('{1} {2}' format: { request method. request uri pathPrintString }) ]) ].
	client := H2Client to:
	          (aContextOrNil ifNil: [ 'http://localhost:' ] ifNotNil: [ 'https://localhost:' ]) , server port printString.
	client tlsSettings: self clientSettings
]

{ #category : 'running' }
H2ZincFallbackTest >> setUp [

	super setUp.
	self serveWith: (self contextAnswering: #none version: 16r0304)
]

{ #category : 'running' }
H2ZincFallbackTest >> tearDown [

	client closeNow.
	server stop.
	super tearDown
]

{ #category : 'tests' }
H2ZincFallbackTest >> testGet [

	#( #refused #none ) do: [ :each |
			self serveWith: (self contextAnswering: each version: 16r0304).
			client fallBackToZinc.
			self assert: (client get: '/a') contents equals: 'GET /a'.
			self assert: client isWithoutHTTP2.
			self assert: (client get: '/b') contents equals: 'GET /b'.
			self assert: server requests size equals: 2 ]
]

{ #category : 'tests' }
H2ZincFallbackTest >> testGetWithTLS12 [

	self serveWith: (self contextAnswering: #none version: 16r0303).
	client fallBackToZinc.
	self assert: (client get: '/a') contents equals: 'GET /a'
]

{ #category : 'tests' }
H2ZincFallbackTest >> testHead [

	| response |
	server stop.
	server := H2HTTP11Server context: nil handler: [ :request |
			          | answer |
			          answer := ZnResponse ok: (ZnEntity text: 'left out').
			          answer clearEntity.
			          answer headers contentLength: 8.
			          answer ].
	client := (H2Client to: 'http://localhost:' , server port printString)
		          fallBackToZinc;
		          yourself.
	response := client head: '/'.
	self assert: response isSuccess.
	self assert: response contentLength equals: 8
]

{ #category : 'tests' }
H2ZincFallbackTest >> testManyRequestsAtOnce [

	| exchanges |
	client fallBackToZinc.
	exchanges := (1 to: 10) collect: [ :each | client getAsync: '/' , each printString ].
	exchanges doWithIndex: [ :each :index | self assert: each value contents equals: 'GET /' , index printString ]
]

{ #category : 'tests' }
H2ZincFallbackTest >> testPost [

	| bytes |
	client fallBackToZinc.
	bytes := (1 to: 300000) collect: [ :each | each \\ 256 ] as: ByteArray.
	self assert: (client post: '/' contents: bytes) contents equals: bytes.
	self assert: server requests size equals: 1
]

{ #category : 'tests' }
H2ZincFallbackTest >> testRefusesTLS11 [
	"RFC 9113, 9.2: HTTP/2 needs TLS 1.2 or later. The fallback takes nothing older either."

	self serveWith: (self contextAnswering: #none version: 16r0302).
	client fallBackToZinc.
	self should: [ client get: '/' ] raise: H2TransportError.
	self assertEmpty: server requests
]

{ #category : 'tests' }
H2ZincFallbackTest >> testServerWithoutTLS [

	self serveWith: nil.
	self should: [ client get: '/' ] raise: H2Error.
	client := H2Client to: 'http://localhost:' , server port printString.
	2 timesRepeat: [ self should: [ client get: '/' ] raise: H2NotSupported ].
	client fallBackToZinc.
	self assert: (client get: '/a') contents equals: 'GET /a'.
	self assert: (client get: '/b') contents equals: 'GET /b'
]

{ #category : 'tests' }
H2ZincFallbackTest >> testStillChecksTheCertificate [

	client
		fallBackToZinc;
		tlsSettings: H2ClientTLSSettings new.
	2 timesRepeat: [ self should: [ client get: '/' ] raise: H2TLSError ].
	self assertEmpty: server requests
]

{ #category : 'tests' }
H2ZincFallbackTest >> testStreamedAnswer [

	| stream |
	client fallBackToZinc.
	stream := (client getAsync: '/abc') response entity stream.
	self assert: (stream next: 5) equals: 'GET /' asByteArray.
	self assert: stream upToEnd equals: 'abc' asByteArray
]

{ #category : 'tests' }
H2ZincFallbackTest >> testTellsThatTheServerHasNoHTTP2 [

	#( #refused #none ) do: [ :each |
			self serveWith: (self contextAnswering: each version: 16r0304).
			self should: [ client get: '/' ] raise: H2NotSupported.
			self assertEmpty: server requests ]
]
