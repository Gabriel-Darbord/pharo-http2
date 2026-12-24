"
I am the headers of a request (RFC 9113, 8.3.1).

	(H2RequestHeaders from: {
		HPACKHeader name: ':method' value: 'GET'.
		HPACKHeader name: ':scheme' value: 'https'.
		HPACKHeader name: ':authority' value: 'example.com'.
		HPACKHeader name: ':path' value: '/items?page=2' }) path
"
Class {
	#name : 'H2RequestHeaders',
	#superclass : 'H2HeaderList',
	#category : 'HTTP2-Core-Messages',
	#package : 'HTTP2-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
H2RequestHeaders class >> pseudoHeaderNames [

	^ #( ':method' ':scheme' ':authority' ':path' )
]

{ #category : 'converting' }
H2RequestHeaders >> asZnRequest [
	"Without its body. Signals an error of Zinc when Zinc does not know the method, or cannot read the path. CONNECT asks for a tunnel and has no path."

	| headers |
	self isConnect ifTrue: [ ^ (ZnUnknownHttpMethod method: self method) signal ].
	headers := self asZnHeaders.
	headers at: 'Host' put: self authority.
	^ ZnRequest new
		  requestLine: (ZnRequestLine method: self method uri: self path);
		  headers: headers;
		  yourself
]

{ #category : 'accessing' }
H2RequestHeaders >> authority [
	"The host with its port. An intermediary that comes from HTTP/1.1 can have kept the Host header instead."

	^ pseudoHeaders at: ':authority' ifAbsent: [ self at: 'host' ifAbsent: [ self signalMalformed: 'The request names no host' ] ]
]

{ #category : 'checking' }
H2RequestHeaders >> check [

	super check.
	self method ifEmpty: [ self signalMalformed: 'The method is empty' ].
	self checkAuthority.
	self isConnect
		ifTrue: [ self checkConnect ]
		ifFalse: [
				self scheme.
				self checkPath ]
]

{ #category : 'checking' }
H2RequestHeaders >> checkAuthority [

	(self authority isEmpty or: [ self authority includes: $@ ]) ifTrue: [
		self signalMalformed: 'The host is empty, or has a user name' ].
	fields do: [ :each |
			(each name = 'host' and: [ (each value sameAs: self authority) not ]) ifTrue: [
				self signalMalformed: 'The request names two hosts' ] ]
]

{ #category : 'checking' }
H2RequestHeaders >> checkConnect [
	"RFC 9113, 8.5"

	((pseudoHeaders includesKey: ':scheme') or: [ pseudoHeaders includesKey: ':path' ]) ifTrue: [
		self signalMalformed: 'CONNECT has no path and no scheme' ]
]

{ #category : 'checking' }
H2RequestHeaders >> checkPath [

	((self path beginsWith: '/') or: [ self path = '*' and: [ self method = 'OPTIONS' ] ]) ifFalse: [
		self signalMalformed: 'The path does not start with a slash' ]
]

{ #category : 'testing' }
H2RequestHeaders >> isConnect [

	^ self method = 'CONNECT'
]

{ #category : 'accessing' }
H2RequestHeaders >> method [

	^ self pseudoHeaderAt: ':method'
]

{ #category : 'accessing' }
H2RequestHeaders >> path [
	"With the query."

	^ self pseudoHeaderAt: ':path'
]

{ #category : 'accessing' }
H2RequestHeaders >> scheme [

	^ self pseudoHeaderAt: ':scheme'
]
