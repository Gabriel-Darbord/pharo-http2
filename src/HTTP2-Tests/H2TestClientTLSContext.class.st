"
I am the side of a client that does what no good client does, to see how a server takes it.

	context := H2TestClientTLSContext settings: anH2ClientTLSSettings with: [ :new |
		           new
			           offeredProtocols: #( 'http/1.1' );
			           onlyVersion: 16r0302 ].
	session := context newSessionFor: 'localhost' speaking: 'h2'

With #systemTrust: I ask an H2TestSystemTrust instead of the system.

I come from grpc-pharo (GRPCTLSTestClientContext at de98faf).
"
Class {
	#name : 'H2TestClientTLSContext',
	#superclass : 'H2ClientTLSContext',
	#instVars : [
		'offeredProtocols',
		'onlyVersion'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestClientTLSContext class >> settings: anH2ClientTLSSettings with: aBlock [
	"The block gets the new context before it is opened."

	^ self basicNew initializeSettings: anH2ClientTLSSettings with: aBlock
]

{ #category : 'initialization' }
H2TestClientTLSContext >> initializeSettings: anH2ClientTLSSettings with: aBlock [

	offeredProtocols := #( 'h2' ).
	aBlock value: self.
	self initializeSettings: anH2ClientTLSSettings stamps: #(  )
]

{ #category : 'private' }
H2TestClientTLSContext >> loadSystemRoots [

	^ systemTrust ifNil: [ super loadSystemRoots ] ifNotNil: [ nil ]
]

{ #category : 'sessions' }
H2TestClientTLSContext >> newSessionFor: serverName speaking: aProtocolName [

	^ H2TestClientTLSSession
		  context: self
		  serverName: serverName
		  protocol: aProtocolName
		  offering: offeredProtocols
]

{ #category : 'configuring' }
H2TestClientTLSContext >> offeredProtocols: aCollection [
	"Names. Without any, the client does not use ALPN."

	offeredProtocols := aCollection
]

{ #category : 'configuring' }
H2TestClientTLSContext >> onlyVersion: anInteger [
	"16r0304 is TLS 1.3, 16r0303 is TLS 1.2, 16r0302 is TLS 1.1."

	onlyVersion := anInteger
]

{ #category : 'private' }
H2TestClientTLSContext >> restrictProtocols [
	"OpenSSL 3 only speaks TLS 1.1 with the lowest level of security. 123 and 124 set the oldest and the newest version."

	| problem |
	problem := super restrictProtocols.
	onlyVersion ifNil: [ ^ problem ].
	self ssl setCipherList: (self asCString: 'DEFAULT:@SECLEVEL=0') context: self address.
	#( 123 124 ) do: [ :command |
			self ssl
				controlContext: self address
				command: command
				number: onlyVersion
				pointer: ExternalAddress null ].
	^ nil
]

{ #category : 'configuring' }
H2TestClientTLSContext >> systemTrust: anH2SystemTrust [

	systemTrust := anH2SystemTrust
]
