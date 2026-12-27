"
I am the session of an H2TestClientTLSContext.

	session := aTestClientTLSContext newSessionFor: 'localhost' speaking: 'h2'.
	session updateKeys
"
Class {
	#name : 'H2TestClientTLSSession',
	#superclass : 'H2ClientTLSSession',
	#instVars : [
		'protocols'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestClientTLSSession class >> context: aContext serverName: aString protocol: aProtocolName offering: aCollection [

	^ self basicNew
		  initializeContext: aContext
		  serverName: aString
		  protocol: aProtocolName
		  offering: aCollection
]

{ #category : 'initialization' }
H2TestClientTLSSession >> initializeContext: aContext serverName: aString protocol: aProtocolName offering: aCollection [

	protocols := aCollection.
	self initializeContext: aContext serverName: aString protocol: aProtocolName
]

{ #category : 'private' }
H2TestClientTLSSession >> offeredProtocols [

	^ ByteArray streamContents: [ :out |
			  protocols do: [ :each |
					  out
						  nextPut: each size;
						  nextPutAll: each utf8Encoded ] ]
]

{ #category : 'private' }
H2TestClientTLSSession >> prepareSide [

	^ protocols ifEmpty: [ self setServerName ] ifNotEmpty: [ super prepareSide ]
]

{ #category : 'data' }
H2TestClientTLSSession >> updateKeys [
	"Asks the server for an answer each time."

	self attempt: [ :address | H2TestLibSSL uniqueInstance updateKeys: address type: 1 ].
	self attempt: [ :address | H2TestLibSSL uniqueInstance shakeHands: address ]
]
