"
I use the client with nginx, whose files are in checks/nginx.conf.

	(H2NginxCheck authorities: 'server.pem')
		check: 'http://localhost:8080';
		check: 'https://localhost:8443';
		checkWithoutHTTP2: 'https://localhost:8444';
		report

I signal an Error when an answer is not the one expected.
"
Class {
	#name : 'H2NginxCheck',
	#superclass : 'Object',
	#instVars : [
		'tlsSettings',
		'report'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2NginxCheck class >> authorities: aFileName [

	^ self new
		  initializeAuthorities: aFileName;
		  yourself
]

{ #category : 'running' }
H2NginxCheck >> check: aUrl [

	| client |
	client := self newClientTo: aUrl.
	[
		self
			checkSmallAnswersOf: client;
			checkFilesOf: client;
			checkManyRequestsOf: client ] ensure: [ client close ]
]

{ #category : 'checks' }
H2NginxCheck >> checkFilesOf: client [
	"Bodies in both directions, around the sizes of a frame and of the first window."

	| sizes |
	sizes := #( 1 16383 16384 16385 65535 65536 1000000 10000000 ).
	sizes do: [ :size |
			| bytes path |
			bytes := (H2RandomExchange noise copyFrom: 1 to: size) asByteArray.
			path := '/files/' , size asString.
			(client put: path contents: bytes) isSuccess ifFalse: [ self error: 'nginx does not take the file' ].
			self expect: bytes from: (client get: path).
			(client delete: path) isSuccess ifFalse: [ self error: 'nginx does not delete the file' ] ].
	self note: ('PUT, GET and DELETE of files up to {1} bytes' format: { sizes last }) for: client
]

{ #category : 'checks' }
H2NginxCheck >> checkManyRequestsOf: client [
	"nginx ends each connection after 100 requests, while others wait. Those go to the next connection."

	| connections |
	connections := IdentitySet new.
	((1 to: 1000) collect: [ :each | client getAsync: '/hello' ]) do: [ :each |
			self expect: 'Hello from nginx' from: each value.
			connections add: each stream connection ].
	connections size > 9 ifFalse: [ self error: 'nginx did not end the connections' ].
	self note: ('1000 requests, over {1} connections that nginx ended' format: { connections size }) for: client
]

{ #category : 'checks' }
H2NginxCheck >> checkSmallAnswersOf: client [

	| head missing |
	self expect: 'Hello from nginx' from: (client get: '/hello').
	head := client head: '/hello'.
	(head isSuccess and: [ head contentLength = 16 ]) ifFalse: [ self error: 'The answer to HEAD is wrong' ].
	missing := client get: '/missing'.
	missing code = 404 ifFalse: [ self error: 'The answer to a wrong path is no 404' ].
	self note: 'GET, HEAD and 404' for: client
]

{ #category : 'running' }
H2NginxCheck >> checkWithoutHTTP2: aUrl [
	"The server has TLS, but HTTP/1.1 only."

	| client |
	client := self newClientTo: aUrl.
	[
		client get: '/hello'.
		self error: 'The client did not say that the server has no HTTP/2' ]
		on: H2NotSupported
		do: [ :error |  ].
	client fallBackToZinc.
	self expect: 'Hello from nginx' from: (client get: '/hello').
	self note: 'H2NotSupported, then HTTP/1.1 with Zinc' for: client
]

{ #category : 'private' }
H2NginxCheck >> expect: contents from: aZnResponse [

	(aZnResponse isSuccess and: [ aZnResponse contents = contents ]) ifFalse: [
		self error: 'Another answer came: ' , aZnResponse statusLine printString ]
]

{ #category : 'initialization' }
H2NginxCheck >> initializeAuthorities: aFileName [

	self initialize.
	report := OrderedCollection new.
	tlsSettings := H2ClientTLSSettings new certificateAuthoritiesFile: aFileName
]

{ #category : 'private' }
H2NginxCheck >> newClientTo: aUrl [

	^ (H2Client to: aUrl)
		  tlsSettings: tlsSettings;
		  timeLimit: 60;
		  yourself
]

{ #category : 'private' }
H2NginxCheck >> note: aString for: aClient [

	report add: ('{1}: {2}' format: {
				 aClient url scheme.
				 aString })
]

{ #category : 'accessing' }
H2NginxCheck >> report [

	^ String lf join: report
]
