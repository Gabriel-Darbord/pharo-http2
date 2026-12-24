"
I am the table of the headers that every connection knows from the start (RFC 7541, appendix A). My first index is 1.

	HPACKStaticTable default headerAt: 2.
	HPACKStaticTable default indexOfName: 'content-type'
"
Class {
	#name : 'HPACKStaticTable',
	#superclass : 'Object',
	#instVars : [
		'headers',
		'indexes',
		'nameIndexes'
	],
	#classInstVars : [
		'default'
	],
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}

{ #category : 'accessing' }
HPACKStaticTable class >> default [

	^ default ifNil: [ default := self new ]
]

{ #category : 'accessing' }
HPACKStaticTable class >> entries [
	"The names with their values, in the order of RFC 7541, appendix A."

	^ #( ':authority' '' ':method' 'GET' ':method' 'POST' ':path' '/' ':path' '/index.html'
		':scheme' 'http' ':scheme' 'https' ':status' '200' ':status' '204' ':status' '206'
		':status' '304' ':status' '400' ':status' '404' ':status' '500' 'accept-charset' ''
		'accept-encoding' 'gzip, deflate' 'accept-language' '' 'accept-ranges' '' 'accept' ''
		'access-control-allow-origin' '' 'age' '' 'allow' '' 'authorization' '' 'cache-control' ''
		'content-disposition' '' 'content-encoding' '' 'content-language' '' 'content-length' ''
		'content-location' '' 'content-range' '' 'content-type' '' 'cookie' '' 'date' '' 'etag' ''
		'expect' '' 'expires' '' 'from' '' 'host' '' 'if-match' '' 'if-modified-since' ''
		'if-none-match' '' 'if-range' '' 'if-unmodified-since' '' 'last-modified' '' 'link' ''
		'location' '' 'max-forwards' '' 'proxy-authenticate' '' 'proxy-authorization' '' 'range' ''
		'referer' '' 'refresh' '' 'retry-after' '' 'server' '' 'set-cookie' ''
		'strict-transport-security' '' 'transfer-encoding' '' 'user-agent' '' 'vary' '' 'via' ''
		'www-authenticate' '' )
]

{ #category : 'class initialization' }
HPACKStaticTable class >> initialize [
	"Pharo sends this when it loads me, so that a table of an older version does not stay."

	default := nil
]

{ #category : 'initialization' }
HPACKStaticTable >> add: aHeader [

	headers add: aHeader.
	indexes at: aHeader put: headers size.
	nameIndexes at: aHeader name ifAbsentPut: [ headers size ]
]

{ #category : 'accessing' }
HPACKStaticTable >> count [

	^ headers size
]

{ #category : 'accessing' }
HPACKStaticTable >> headerAt: anInteger [

	^ headers at: anInteger
]

{ #category : 'accessing' }
HPACKStaticTable >> indexOf: aHeader [
	"nil when I do not have it."

	^ indexes at: aHeader ifAbsent: [ nil ]
]

{ #category : 'accessing' }
HPACKStaticTable >> indexOfName: aString [
	"The first header with this name, or nil."

	^ nameIndexes at: aString ifAbsent: [ nil ]
]

{ #category : 'initialization' }
HPACKStaticTable >> initialize [

	super initialize.
	headers := OrderedCollection new.
	indexes := Dictionary new.
	nameIndexes := Dictionary new.
	self class entries pairsDo: [ :name :value | self add: (HPACKHeader name: name value: value) ].
	headers := headers asArray
]
