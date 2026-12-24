"
I am what the connections of a server share. During the handshake OpenSSL asks me which of the protocols of the client I choose (ALPN, RFC 7301). I choose h2, and refuse a client that offers others only.

	session := aServerTLSSettings context newSession

- callback: the block that OpenSSL calls. It has to stay in memory as long as a connection can need it, so each session keeps me.
"
Class {
	#name : 'H2ServerTLSContext',
	#superclass : 'H2TLSContext',
	#instVars : [
		'callback'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'private' }
H2ServerTLSContext >> choose: chosen size: chosenSize from: offered size: offeredSize [
	"OpenSSL has checked the form of what the client offers: the size of each name, then the name. The answer points into it."

	| position |
	position := self positionOfProtocolIn: (offered copyFrom: 1 to: offeredSize).
	position = 0 ifTrue: [ ^ self refuse ].
	chosen pointerAt: 1 put: offered + position.
	chosenSize unsignedByteAt: 1 put: 2.
	^ 0
]

{ #category : 'private' }
H2ServerTLSContext >> method [

	^ self ssl serverMethod
]

{ #category : 'sessions' }
H2ServerTLSContext >> newSession [

	^ H2ServerTLSSession context: self
]

{ #category : 'private' }
H2ServerTLSContext >> positionOfProtocolIn: aByteArray [
	"The one of the size before h2. 0 when it is not offered."

	| position |
	position := 1.
	[ position <= aByteArray size ] whileTrue: [
			| next |
			next := position + (aByteArray at: position) + 1.
			(aByteArray copyFrom: position to: (next - 1 min: aByteArray size)) = #[ 2 104 50 ] ifTrue: [ ^ position ].
			position := next ].
	^ 0
]

{ #category : 'private' }
H2ServerTLSContext >> prepareSide [
	"Nobody has to remember the clients: they keep what they need to come back (session tickets)."

	self ssl
		controlContext: self address
		command: self setSessionCacheMode
		number: 0
		pointer: ExternalAddress null.
	callback := FFICallback
		            signature:
		            #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize #, void #* argument ) )
		            block: [ :ssl :chosen :chosenSize :offered :offeredSize :argument |
				            self
					            choose: chosen
					            size: chosenSize
					            from: offered
					            size: offeredSize ].
	self ssl setProtocolCallback: callback argument: ExternalAddress null context: self address.
	^ nil
]

{ #category : 'constants' }
H2ServerTLSContext >> refuse [
	"SSL_TLSEXT_ERR_ALERT_FATAL. The client gets the alert no_application_protocol (RFC 7301, 3.2)."

	^ 2
]

{ #category : 'constants' }
H2ServerTLSContext >> setSessionCacheMode [
	"SSL_CTRL_SET_SESS_CACHE_MODE"

	^ 44
]
