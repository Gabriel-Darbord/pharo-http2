"
I am the headers of an answer (RFC 9113, 8.3.2).

	(H2ResponseHeaders from: { HPACKHeader name: ':status' value: '200' }) status
"
Class {
	#name : 'H2ResponseHeaders',
	#superclass : 'H2HeaderList',
	#category : 'HTTP2-Core-Messages',
	#package : 'HTTP2-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
H2ResponseHeaders class >> pseudoHeaderNames [

	^ #( ':status' )
]

{ #category : 'converting' }
H2ResponseHeaders >> asZnResponse [
	"Without its body. Zinc has no name for HTTP/2, so its version says HTTP/1.1."

	^ ZnResponse new
		  statusLine: (ZnStatusLine code: self status);
		  headers: self asZnHeaders;
		  yourself
]

{ #category : 'checking' }
H2ResponseHeaders >> check [
	"101 changes the protocol of a connection, which HTTP/2 does not allow (RFC 9113, 8.6)."

	super check.
	((self pseudoHeaderAt: ':status') size = 3 and: [ self status >= 100 and: [ self status ~= 101 ] ]) ifFalse: [
		self signalMalformed: 'The status is not allowed' ]
]

{ #category : 'testing' }
H2ResponseHeaders >> isInterim [
	"Whether the answer itself comes later (RFC 9110, 15.2)."

	^ self status < 200
]

{ #category : 'accessing' }
H2ResponseHeaders >> status [

	^ self numberFrom: (self pseudoHeaderAt: ':status')
]
