"
I am what the connections of a server share: its certificate and its key, and the authorities of its clients.

	session := aServerTLSSettings context newSession

During the handshake OpenSSL asks which of the protocols of the client to choose (ALPN, RFC 7301). I choose h2, or else http/1.1 when my settings accept it, and refuse a client that offers others only.

A client can resume a session with a ticket, which saves the server a signature. Only I can read my tickets, so they end with me. When I ask for certificates I give no ticket: each connection shows its certificate, and each is checked.
"
Class {
	#name : 'H2ServerTLSContext',
	#superclass : 'H2TLSContext',
	#classVars : [
		'CallbackSession',
		'ProtocolCallback'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'choosing the protocol' }
H2ServerTLSContext class >> choose: chosen size: chosenSize from: offered size: offeredSize acceptingHTTP11: aBoolean [
	"OpenSSL has checked the form of what the client offers: the size of each name, then the name. The answer points into it. 0 is SSL_TLSEXT_ERR_OK. 2 is SSL_TLSEXT_ERR_ALERT_FATAL: the client gets the alert no_application_protocol (RFC 7301, 3.2)."

	| names position |
	names := offered copyFrom: 1 to: offeredSize.
	position := self positionOf: 'h2' in: names.
	(position = 0 and: [ aBoolean ]) ifTrue: [ position := self positionOf: 'http/1.1' in: names ].
	position = 0 ifTrue: [ ^ 2 ].
	chosen pointerAt: 1 put: offered + position.
	chosenSize unsignedByteAt: 1 put: (offered unsignedByteAt: position).
	^ 0
]

{ #category : 'class initialization' }
H2ServerTLSContext class >> initialize [
	"A server can run while a new version of me is loaded. Its context knows the callback by its address, so this one has to live on, and only its block becomes that of the new version."

	ProtocolCallback ifNotNil: [ self prepareCallback: ProtocolCallback ]
]

{ #category : 'choosing the protocol' }
H2ServerTLSContext class >> positionOf: aName in: aByteArray [
	"The one of the size before the name. 0 when it is not there."

	| entry position |
	entry := (ByteArray with: aName size) , aName asByteArray.
	position := 1.
	[ position <= aByteArray size ] whileTrue: [
			| next |
			next := position + (aByteArray at: position) + 1.
			(aByteArray copyFrom: position to: (next - 1 min: aByteArray size)) = entry ifTrue: [ ^ position ].
			position := next ].
	^ 0
]

{ #category : 'choosing the protocol' }
H2ServerTLSContext class >> prepareCallback: anFFICallback [
	"A context that accepts HTTP/1.1 gives an argument that is not null."

	^ anFFICallback
		  signature:
			  #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize #, void #* argument ) )
		  block: [ :ssl :chosen :chosenSize :offered :offeredSize :argument |
				  self
					  choose: chosen
					  size: chosenSize
					  from: offered
					  size: offeredSize
					  acceptingHTTP11: argument isNull not ];
		  yourself
]

{ #category : 'choosing the protocol' }
H2ServerTLSContext class >> protocolCallback [
	"One for all contexts. OpenSSL knows it by its address, which an image that is started again has lost. I keep it, for Pharo forgets a callback that nobody holds. Who asks holds OpenSSL."

	CallbackSession == Smalltalk session ifFalse: [
			ProtocolCallback := self prepareCallback: FFICallback new.
			CallbackSession := Smalltalk session ].
	^ ProtocolCallback
]

{ #category : 'testing' }
H2ServerTLSContext >> acceptsHTTP11 [

	^ settings acceptsHTTP11
]

{ #category : 'private' }
H2ServerTLSContext >> chooseProtocols [

	self ssl
		setProtocolCallback: H2ServerTLSContext protocolCallback
		argument: (ExternalAddress fromAddress: self acceptsHTTP11 asBit)
		context: self address
]

{ #category : 'constants' }
H2ServerTLSContext >> failWithoutCertificate [
	"SSL_VERIFY_FAIL_IF_NO_PEER_CERT"

	^ 2
]

{ #category : 'testing' }
H2ServerTLSContext >> isVerifying [
	"Whether a client is asked for its certificate."

	^ settings asksForClientCertificate
]

{ #category : 'private' }
H2ServerTLSContext >> loadAuthorities [
	"The client is told the names of the authorities, for it can have several certificates."

	| authorities |
	self ssl
		setVerifyMode: (settings requiresClientCertificate
				 ifTrue: [ self verifyPeer + self failWithoutCertificate ]
				 ifFalse: [ self verifyPeer ])
		callback: ExternalAddress null
		context: self address.
	self crypto trustEachGivenCertificate: (self ssl verifyParametersOfContext: self address).
	authorities := settings clientAuthorities.
	^ self
		  problem: ('The authorities of the clients cannot be read from {1}' format: { authorities origin })
		  with: authorities
		  unlessSucceeds: [ self trustCertificatesOf: authorities ]
]

{ #category : 'private' }
H2ServerTLSContext >> method [

	^ self ssl serverMethod
]

{ #category : 'sessions' }
H2ServerTLSContext >> newSession [

	^ H2ServerTLSSession context: self
]

{ #category : 'constants' }
H2ServerTLSContext >> noTicket [
	"SSL_OP_NO_TICKET"

	^ 16r4000
]

{ #category : 'private' }
H2ServerTLSContext >> prepareSide [

	settings securityLevel ifNotNil: [ :level | self ssl setSecurityLevel: level context: self address ].
	self
		chooseProtocols;
		restrictSessions.
	^ self isVerifying ifTrue: [ self loadAuthorities ]
]

{ #category : 'private' }
H2ServerTLSContext >> restrictSessions [
	"Nobody here has to remember the clients: a ticket holds the state of its session. See the comment of the class for when there is none."

	self ssl
		controlContext: self address
		command: self setSessionCacheMode
		number: 0
		pointer: ExternalAddress null.
	self isVerifying ifFalse: [ ^ self ].
	self ssl
		setOptions: self noTicket context: self address;
		setTicketCount: 0 context: self address
]

{ #category : 'constants' }
H2ServerTLSContext >> setSessionCacheMode [
	"SSL_CTRL_SET_SESS_CACHE_MODE"

	^ 44
]

{ #category : 'private' }
H2ServerTLSContext >> trustCertificatesOf: anH2TLSPem [

	| store |
	store := self ssl certificateStoreOfContext: self address.
	^ self crypto certificatesFrom: anH2TLSPem do: [ :certificate |
			  (self crypto addCertificate: certificate toStore: store) = 1
				  ifTrue: [ self ssl addClientAuthority: certificate context: self address ]
				  ifFalse: [ 0 ] ]
]
