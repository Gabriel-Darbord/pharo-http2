"
I am what comes before the body of a request over HTTP/1.1: its first line and its headers (RFC 9112).

	head := H1RequestHead line: 'GET /items HTTP/1.1'.
	head addLine: 'Host: example.com'.
	head headersWithScheme: 'http'

The answer is the headers that the same request has in HTTP/2. So a handler sees no difference, and the rules that are the same are checked in one place, H2RequestHeaders.

What I check myself is particular to HTTP/1.1. Two programs that do not agree where a request ends take a part of one for another (request smuggling). So I refuse what can be understood in two ways, and repair nothing. H1Refusal says why.

- target: the second word of the first line, mostly a path;
- minorVersion: 1 for HTTP/1.1, 0 for HTTP/1.0;
- fields: an association for each header, with its name in lowercase.

"
Class {
	#name : 'H1RequestHead',
	#superclass : 'Object',
	#instVars : [
		'method',
		'target',
		'minorVersion',
		'fields'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'reading' }
H1RequestHead class >> fieldIn: aString [
	"An association for one line of headers or of trailers. No space comes between the name and the colon (RFC 9112, 5.1)."

	| colon fieldName |
	colon := aString indexOf: $:.
	fieldName := (aString first: (colon - 1 max: 0)) asLowercase.
	(self isWord: fieldName) ifFalse: [ H1Refusal status: 400 text: 'A header has no name, or a wrong one' ].
	^ fieldName -> ((aString allButFirst: colon) trimBoth: [ :each | each = Character space or: [ each = Character tab ] ])
]

{ #category : 'testing' }
H1RequestHead class >> isWord: aString [
	"Visible ASCII."

	^ aString isNotEmpty and: [ aString allSatisfy: [ :each | each asInteger between: 33 and: 126 ] ]
]

{ #category : 'instance creation' }
H1RequestHead class >> line: aString [
	"The first line, without its end."

	^ self basicNew initializeLine: aString
]

{ #category : 'adding' }
H1RequestHead >> addLine: aString [
	"One header. A line that goes on in the next one starts with a space, so its name is wrong (RFC 9112, 5.2)."

	fields add: (self class fieldIn: aString)
]

{ #category : 'accessing' }
H1RequestHead >> authorityAndPath [
	"The target is a path, or a whole address, whose host then counts (RFC 9112, 3.2.2)."

	| host rest end |
	host := self host.
	(target first = $/ or: [ target = '*' ]) ifTrue: [ ^ host -> target ].
	rest := self targetWithoutScheme.
	end := rest findFirst: [ :each | '/?' includes: each ].
	end = 0 ifTrue: [
			^ rest -> (method = 'OPTIONS'
				   ifTrue: [ '*' ]
				   ifFalse: [ '/' ]) ].
	^ (rest first: end - 1) -> ((rest at: end) = $/
		   ifTrue: [ rest allButFirst: end - 1 ]
		   ifFalse: [ '/' , (rest allButFirst: end - 1) ])
]

{ #category : 'accessing' }
H1RequestHead >> connectionOptions [
	"What the Connection headers say: close or keep-alive, and the names of headers that concern only this connection (RFC 9110, 7.6.1)."

	^ (self valuesOf: 'connection') flatCollect: [ :each | each asLowercase findTokens: ', ' , String tab ]
]

{ #category : 'accessing' }
H1RequestHead >> contentLength [
	"0 without a body. The same length twice is no doubt, two lengths are."

	| lengths |
	lengths := (self valuesOf: 'content-length') asSet.
	lengths ifEmpty: [ ^ 0 ].
	(lengths size = 1 and: [ lengths anyOne size between: 1 and: 18 ]) ifFalse: [ self refuse: 'The length of the body is not clear' ].
	(lengths anyOne allSatisfy: [ :each | each between: $0 and: $9 ]) ifFalse: [
		self refuse: 'The length of the body is not a number' ].
	^ lengths anyOne asInteger
]

{ #category : 'private' }
H1RequestHead >> headerFrom: anAssociation [
	"A log hides what is sensitive."

	^ (#( 'authorization' 'proxy-authorization' 'cookie' ) includes: anAssociation key)
		  ifTrue: [ HPACKHeader sensitiveName: anAssociation key value: anAssociation value ]
		  ifFalse: [ HPACKHeader name: anAssociation key value: anAssociation value ]
]

{ #category : 'converting' }
H1RequestHead >> headersWithScheme: aString [
	"Those of the same request in HTTP/2, as HPACKHeaders. What only concerns the connection is left out, and a stranger can name thousands of such headers, hence the set. CONNECT would make a tunnel of it."

	| place dropped |
	method = 'CONNECT' ifTrue: [ H1Refusal status: 501 text: 'This server is no proxy' ].
	place := self authorityAndPath.
	dropped := H2MessageWriter connectionNames asSet.
	dropped addAll: self connectionOptions.
	self isOld ifTrue: [ dropped add: 'expect' ].
	^ Array streamContents: [ :stream |
			  stream
				  nextPut: (HPACKHeader name: ':method' value: method);
				  nextPut: (HPACKHeader name: ':scheme' value: aString);
				  nextPut: (HPACKHeader name: ':authority' value: place key);
				  nextPut: (HPACKHeader name: ':path' value: place value).
			  fields do: [ :each | (dropped includes: each key) ifFalse: [ stream nextPut: (self headerFrom: each) ] ] ]
]

{ #category : 'accessing' }
H1RequestHead >> host [
	"RFC 9112, 3.2. A client of HTTP/1.0 can leave it out."

	| hosts |
	hosts := self valuesOf: 'host'.
	(hosts isEmpty and: [ self isOld ]) ifTrue: [ ^ 'localhost' ].
	hosts size = 1 ifFalse: [ self refuse: 'The request names no host, or several' ].
	^ hosts first
]

{ #category : 'initialization' }
H1RequestHead >> initializeLine: aString [
	"Who does not even name HTTP can speak anything, and a broken HTTP/2 too. An answer in HTTP/1.1 would tell such a client nothing."

	| words |
	self initialize.
	fields := OrderedCollection new.
	(aString includesSubstring: 'HTTP/') ifFalse: [
		H2ConnectionError signalCode: H2ErrorCode protocolError text: 'The client does not speak HTTP' ].
	words := Character space split: aString.
	(words size = 3 and: [ words allSatisfy: [ :each | self class isWord: each ] ]) ifFalse: [
		self refuse: 'The first line is not a method, a target and a version' ].
	method := words first.
	target := words second.
	self readVersion: words third
]

{ #category : 'testing' }
H1RequestHead >> isChunked [
	"RFC 9112, 6.1 and 6.3. Who sends a length too may want another program to read the request in another way."

	| codings |
	codings := self valuesOf: 'transfer-encoding'.
	codings ifEmpty: [ ^ false ].
	(self isOld or: [ (self valuesOf: 'content-length') isNotEmpty ]) ifTrue: [
		self refuse: 'Transfer-Encoding does not belong here' ].
	(codings size = 1 and: [ codings first asLowercase = 'chunked' ]) ifFalse: [
		H1Refusal status: 501 text: 'The body comes in a form that is not known' ].
	^ true
]

{ #category : 'testing' }
H1RequestHead >> isLast [
	"Whether the connection ends after the answer (RFC 9112, 9.3)."

	^ self isOld or: [ self connectionOptions includes: 'close' ]
]

{ #category : 'testing' }
H1RequestHead >> isOld [
	"Whether the client speaks HTTP/1.0. It knows no chunks then, and no interim answer."

	^ minorVersion = 0
]

{ #category : 'initialization' }
H1RequestHead >> readVersion: aString [
	"All of HTTP/1 is read in the same way (RFC 9110, 2.5)."

	(aString size = 8 and: [ (aString beginsWith: 'HTTP/') and: [ (aString at: 7) = $. and: [ aString last isDigit ] ] ]) ifFalse: [
		self refuse: 'The version is wrong' ].
	(aString at: 6) = $1 ifFalse: [ H1Refusal status: 505 text: 'The client speaks another version of HTTP' ].
	minorVersion := aString last digitValue
]

{ #category : 'private' }
H1RequestHead >> refuse: aString [

	H1Refusal status: 400 text: aString
]

{ #category : 'private' }
H1RequestHead >> targetWithoutScheme [

	#( 'http://' 'https://' ) do: [ :each |
		(target beginsWith: each caseSensitive: false) ifTrue: [ ^ target allButFirst: each size ] ].
	self refuse: 'The target is neither a path nor an address'
]

{ #category : 'accessing' }
H1RequestHead >> valuesOf: aName [

	^ fields select: [ :each | each key = aName ] thenCollect: [ :each | each value ]
]
