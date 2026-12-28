"
I am the headers of one message. I am created only when they follow the rules of RFC 9113, 8.2 and 8.3; otherwise H2MalformedMessage says what is wrong.

	H2ResponseHeaders from: {
		HPACKHeader name: ':status' value: '200'.
		HPACKHeader name: 'content-type' value: 'text/plain' }

The pseudo-headers are those whose name starts with a colon. They say what HTTP/1.1 has in its first line. My fields are the others, each an HPACKHeader, in their order.
"
Class {
	#name : 'H2HeaderList',
	#superclass : 'Object',
	#instVars : [
		'pseudoHeaders',
		'fields'
	],
	#category : 'HTTP2-Core-Messages',
	#package : 'HTTP2-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
H2HeaderList class >> connectionHeaderNames [
	"They belong to HTTP/1.1, where a connection carries one message at a time (RFC 9113, 8.2.2)."

	^ #( 'connection' 'keep-alive' 'proxy-connection' 'transfer-encoding' 'upgrade' )
]

{ #category : 'accessing' }
H2HeaderList class >> connectionOptionsIn: values [
	"What the values of all Connection headers of a message in HTTP/1.1 say, in lowercase: close or keep-alive, and the names of headers that concern only this connection (RFC 9110, 7.6.1). Spaces and tabs can stand around a comma."

	^ values flatCollect: [ :each | each asLowercase findTokens: ', ' , String tab ]
]

{ #category : 'instance creation' }
H2HeaderList class >> from: headers [
	"Signals H2MalformedMessage when they break a rule."

	^ self basicNew initializeHeaders: headers
]

{ #category : 'accessing' }
H2HeaderList class >> pseudoHeaderNames [

	^ self subclassResponsibility
]

{ #category : 'initialization' }
H2HeaderList >> addPseudoHeader: aHeader [

	fields ifNotEmpty: [ self signalMalformed: 'A pseudo-header comes after the other headers' ].
	(self class pseudoHeaderNames includes: aHeader name) ifFalse: [ self signalMalformed: 'A pseudo-header does not belong here' ].
	(pseudoHeaders includesKey: aHeader name) ifTrue: [ self signalMalformed: 'A pseudo-header comes twice' ].
	self checkValue: aHeader value.
	pseudoHeaders at: aHeader name put: aHeader value
]

{ #category : 'converting' }
H2HeaderList >> asZnHeaders [
	"Zinc keeps one of several equal values of a header."

	| headers cookies |
	headers := ZnHeaders new.
	cookies := OrderedCollection new.
	fields do: [ :each |
			each name = 'cookie'
				ifTrue: [ cookies add: each value ]
				ifFalse: [ headers at: each name add: each value ] ].
	cookies ifNotEmpty: [ headers at: 'Cookie' put: (self joinCookies: cookies) ].
	^ headers
]

{ #category : 'accessing' }
H2HeaderList >> at: aName ifAbsent: aBlock [
	"The first value of a header."

	^ (fields detect: [ :each | each name = aName ] ifNone: [ ^ aBlock value ]) value
]

{ #category : 'checking' }
H2HeaderList >> check [
	"What concerns all my headers together."

	self contentLength
]

{ #category : 'checking' }
H2HeaderList >> checkField: aHeader [

	(self isName: aHeader name) ifFalse: [ self signalMalformed: 'A header name has a character that is not allowed, or none' ].
	(self class connectionHeaderNames includes: aHeader name) ifTrue: [
		self signalMalformed: ('The header {1} belongs to HTTP/1.1' format: { aHeader name }) ].
	(aHeader name = 'te' and: [ aHeader value asLowercase ~= 'trailers' ]) ifTrue: [
		self signalMalformed: 'The header te can only be trailers' ].
	self checkValue: aHeader value
]

{ #category : 'checking' }
H2HeaderList >> checkValue: aString [
	"Bytes, no end of a line inside, and no space at an end (RFC 9113, 8.2.1)."

	aString ifEmpty: [ ^ self ].
	(aString anySatisfy: [ :each | #( 0 10 13 ) includes: each asInteger ]) ifTrue: [
		self signalMalformed: 'A header value has a character that is not allowed' ].
	aString isWideString ifTrue: [ self signalMalformed: 'A header value has a character that is more than one byte' ].
	((self isBlank: aString first) or: [ self isBlank: aString last ]) ifTrue: [
		self signalMalformed: 'A header value starts or ends with a space' ]
]

{ #category : 'accessing' }
H2HeaderList >> contentLength [
	"nil when the message does not say it."

	| length |
	fields do: [ :each |
			each name = 'content-length' ifTrue: [
					| value |
					value := self numberFrom: each value.
					(length isNil or: [ length = value ]) ifFalse: [ self signalMalformed: 'The message has two different lengths' ].
					length := value ] ].
	^ length
]

{ #category : 'accessing' }
H2HeaderList >> fields [
	"An HPACKHeader for each header that is not a pseudo-header."

	^ fields
]

{ #category : 'accessing' }
H2HeaderList >> headers [
	"All of them, the pseudo-headers first."

	^ Array streamContents: [ :stream |
			  self class pseudoHeaderNames do: [ :name |
				  pseudoHeaders at: name ifPresent: [ :value | stream nextPut: (HPACKHeader name: name value: value) ] ].
			  stream nextPutAll: fields ]
]

{ #category : 'initialization' }
H2HeaderList >> initializeHeaders: headers [

	self initialize.
	pseudoHeaders := Dictionary new.
	fields := OrderedCollection new: headers size.
	headers do: [ :each | self readHeader: each ].
	self check
]

{ #category : 'checking' }
H2HeaderList >> isBlank: aCharacter [

	^ #( 32 9 ) includes: aCharacter asInteger
]

{ #category : 'testing' }
H2HeaderList >> isCompressed [

	^ (self at: 'content-encoding' ifAbsent: [ 'identity' ]) asLowercase ~= 'identity'
]

{ #category : 'checking' }
H2HeaderList >> isName: aString [
	"Visible ASCII without uppercase letters and without a colon (RFC 9113, 8.2.1)."

	^ aString isNotEmpty and: [
			  aString allSatisfy: [ :each |
					  | code |
					  code := each asInteger.
					  code > 32 and: [ code < 127 and: [ code ~= 58 and: [ (code between: 65 and: 90) not ] ] ] ] ]
]

{ #category : 'converting' }
H2HeaderList >> joinCookies: aCollection [
	"HTTP/2 can send each cookie as a header of its own (RFC 9113, 8.2.3)."

	^ String streamContents: [ :stream | aCollection do: [ :each | stream << each ] separatedBy: [ stream << '; ' ] ]
]

{ #category : 'private' }
H2HeaderList >> numberFrom: aString [

	(aString isNotEmpty and: [ aString size < 19 and: [ aString allSatisfy: [ :each | each between: $0 and: $9 ] ] ]) ifFalse: [
		self signalMalformed: 'A number in a header is wrong' ].
	^ aString asInteger
]

{ #category : 'private' }
H2HeaderList >> pseudoHeaderAt: aName [

	^ pseudoHeaders at: aName ifAbsent: [ self signalMalformed: ('The header {1} is missing' format: { aName }) ]
]

{ #category : 'private' }
H2HeaderList >> readHeader: aHeader [

	(aHeader name beginsWith: ':')
		ifTrue: [ self addPseudoHeader: aHeader ]
		ifFalse: [
				self checkField: aHeader.
				fields add: aHeader ]
]

{ #category : 'checking' }
H2HeaderList >> signalMalformed: aString [

	H2MalformedMessage signal: aString
]

{ #category : 'accessing' }
H2HeaderList >> size [
	"As SETTINGS_MAX_HEADER_LIST_SIZE counts it."

	^ self headers sumNumbers: [ :each | each size ]
]
