"
I add what a test needs to make one side of TLS do rare things.

	H2TestLibSSL uniqueInstance updateKeys: session type: 1
"
Class {
	#name : 'H2TestLibSSL',
	#superclass : 'H2LibSSL',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'connection' }
H2TestLibSSL >> serverNameOf: ssl type: type [
	"What the client told. Can be null."

	^ self ffiCall: #( void * SSL_get_servername #( void * ssl , int type ) )
]

{ #category : 'connection' }
H2TestLibSSL >> shakeHands: ssl [
	"Sends a change of the keys that is under way."

	^ self ffiCall: #( int SSL_do_handshake #( void * ssl ) )
]

{ #category : 'connection' }
H2TestLibSSL >> updateKeys: ssl type: type [
	"With type 1, the other side must change its keys too. Only TLS 1.3 has this."

	^ self ffiCall: #( int SSL_key_update #( void * ssl , int type ) )
]
