"
I am the server side of TLS of an H2TestTLSContext. I take a client of any protocol.
"
Class {
	#name : 'H2TestTLSSession',
	#superclass : 'H2ServerTLSSession',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'private' }
H2TestTLSSession >> acceptsProtocol: aStringOrNil [

	^ true
]

{ #category : 'accessing' }
H2TestTLSSession >> clientSaysServerName [
	"nil when it told none."

	| name |
	name := self whileOpen: [ :address | H2TestLibSSL uniqueInstance serverNameOf: address type: 0 ].
	^ name isNull ifFalse: [ name bytesFromCString utf8Decoded ]
]
