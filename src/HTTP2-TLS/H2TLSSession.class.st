"
I am one side of TLS on one connection. I only compute: I never touch the network. What comes from the other side is given to me, and what goes to it is taken from me. My subclasses are the two sides, H2ClientTLSSession and H2ServerTLSSession.

	session handshake. ""false: I need an answer of the other side first""
	count := session takeOutputInto: buffer. ""to be sent""
	session receive: bytes count: bytes size.

Once #handshake answers true, #applicationProtocol tells what both sides speak, and #peerCertificate who the other side is. Then #encrypt:from:count: and #decryptInto:startingAt:count: do the work, with #takeOutputInto: and #receive:count: on the side of the network. H2TLSTransport does all this.

OpenSSL works for me, with two buffers in memory (BIO) in the place of a socket. Reading can also make output: TLS answers some messages by itself, for example when the other side changes its keys.

A process can encrypt while another one decrypts. An SSL of OpenSSL is not made for two processes at once, so each of my messages has OpenSSL for itself while it computes, and never waits meanwhile. After a failure I signal the same error each time. Once I am freed, I signal H2TransportError.

- context: kept, because the handshake calls the block that my context gave to OpenSSL;
- failure: the first error, never signaled itself;
- received: counts what comes, because the other side could change its keys without end, see H2TLSRecordCount;
- buffer: for one record of data, made when the first one comes or goes.
"
Class {
	#name : 'H2TLSSession',
	#superclass : 'Object',
	#instVars : [
		'context',
		'handle',
		'input',
		'output',
		'buffer',
		'isEstablished',
		'hasEnded',
		'failure',
		'received'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSSession class >> context: anH2TLSContext [

	^ self basicNew initializeContext: anH2TLSContext
]

{ #category : 'constants' }
H2TLSSession class >> maxRecordSize [
	"How many bytes of data fit in one record of TLS"

	^ 16384
]

{ #category : 'private' }
H2TLSSession >> acceptsProtocol: aStringOrNil [

	^ aStringOrNil = 'h2'
]

{ #category : 'handshake' }
H2TLSSession >> applicationProtocol [
	"The one that the server chose (ALPN), or nil"

	| pointerHolder sizeHolder |
	pointerHolder := ByteArray new: 8.
	sizeHolder := ByteArray new: 4.
	^ self whileOpen: [ :address |
			  | size |
			  self ssl selectedProtocolInto: pointerHolder size: sizeHolder connection: address.
			  size := sizeHolder unsignedLongAt: 1.
			  size = 0 ifFalse: [ ((pointerHolder pointerAt: 1) copyFrom: 1 to: size) utf8Decoded ] ]
]

{ #category : 'private' }
H2TLSSession >> attempt: aBlock [
	"Answers what the block does, when it is more than 0. Otherwise finds out why at once, before another connection uses OpenSSL."

	| result |
	self checkFailure.
	result := self whileOpen: [ :address |
			          self crypto clearErrors.
			          self countOf: (aBlock value: address) ].
	self checkFailure.
	^ result
]

{ #category : 'private' }
H2TLSSession >> buffer [
	"For one record of data. The handshake does not need it. Whoever asks has OpenSSL for itself."

	^ buffer ifNil: [ buffer := ByteArray new: self class maxRecordSize ]
]

{ #category : 'private' }
H2TLSSession >> checkCertificate [
	"OpenSSL has checked it during the handshake."

	
]

{ #category : 'private' }
H2TLSSession >> checkFailure [

	failure ifNotNil: [ failure signalAgain ]
]

{ #category : 'private' }
H2TLSSession >> checkProtocol [
	"Another side that does not know ALPN finishes the handshake too."

	(self acceptsProtocol: self applicationProtocol) ifFalse: [ failure := self protocolFailure ].
	self checkFailure
]

{ #category : 'private' }
H2TLSSession >> countOf: result [
	"When OpenSSL wants to read, it has worked through all that came."

	| error |
	result > 0 ifTrue: [ ^ result ].
	error := self ssl errorOfConnection: handle address result: result.
	error = self wantsRead ifTrue: [
			received isExcessive ifTrue: [ failure := self failureText: self excessText ].
			^ 0 ].
	error = self hasNoMore
		ifTrue: [ hasEnded := true ]
		ifFalse: [ failure := self failureFor: self crypto firstError ].
	^ 0
]

{ #category : 'private' }
H2TLSSession >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'data' }
H2TLSSession >> decryptInto: aByteArray startingAt: start count: count [
	"Answers the number of bytes, at most that of one record. 0 means that more has to come from the server first, or that it has ended.
	A record is counted when it is read to its end. A reader often asks for exactly what is left of it, so only OpenSSL knows then."

	^ self attempt: [ :address |
			  | read |
			  read := self ssl read: address into: self buffer count: (count min: buffer size).
			  read > 0 ifTrue: [
					  (read < count or: [ (self ssl unreadCountOf: address) = 0 ]) ifTrue: [ received noteData ].
					  aByteArray
						  replaceFrom: start
						  to: start + read - 1
						  with: buffer
						  startingAt: 1 ].
			  read ]
]

{ #category : 'data' }
H2TLSSession >> encrypt: aByteArray from: start count: count [
	"At most maxRecordSize bytes."

	| written |
	written := self attempt: [ :address |
			           self buffer
				           replaceFrom: 1
				           to: count
				           with: aByteArray
				           startingAt: start.
			           self ssl write: address from: buffer count: count ].
	written = 0 ifTrue: [ H2TransportError signal: 'TLS takes no more data' ]
]

{ #category : 'data' }
H2TLSSession >> end [
	"Makes the message that tells the other side that nothing more comes (close_notify). Before the handshake is finished, and after a failure, there is no such message."

	(isEstablished and: [ failure isNil ]) ifFalse: [ ^ self ].
	H2OpenSSLLibrary critical: [ handle isFree ifFalse: [ self ssl shutdown: handle address ] ]
]

{ #category : 'private' }
H2TLSSession >> excessText [

	^ 'The other side sends too many messages of TLS without data'
]

{ #category : 'private' }
H2TLSSession >> failureFor: error [
	"Only the handshake checks a certificate. OpenSSL says which rule it breaks, but not in its error."

	| result |
	isEstablished ifTrue: [ ^ self failureText: 'TLS failed: ' , (self crypto textOfError: error) ].
	(self isProtocolRefusal: error) ifTrue: [ ^ self protocolFailure ].
	result := context isVerifyingWithOpenSSL
		          ifTrue: [ self ssl verifyResultOfConnection: handle address ]
		          ifFalse: [ 0 ].
	^ self failureText: (result = 0
			   ifTrue: [ 'The TLS handshake failed: ' , (self crypto textOfError: error) ]
			   ifFalse: [ self refusalText: result ])
]

{ #category : 'private' }
H2TLSSession >> failureText: aString [

	^ H2TLSError new
		  messageText: aString;
		  yourself
]

{ #category : 'freeing' }
H2TLSSession >> free [

	handle ifNotNil: [ handle free ]
]

{ #category : 'handshake' }
H2TLSSession >> handshake [
	"Answers whether it is finished. If not, the other side has to answer first."

	isEstablished ifTrue: [ ^ true ].
	(self attempt: [ :address | self handshakeOn: address ]) > 0 ifFalse: [ ^ false ].
	self checkCertificate.
	self checkProtocol.
	^ isEstablished := true
]

{ #category : 'private' }
H2TLSSession >> handshakeOn: address [

	^ self subclassResponsibility
]

{ #category : 'testing' }
H2TLSSession >> hasEnded [
	"Whether the server has said that it sends nothing more (close_notify)"

	^ hasEnded
]

{ #category : 'constants' }
H2TLSSession >> hasNoMore [
	"SSL_ERROR_ZERO_RETURN"

	^ 6
]

{ #category : 'initialization' }
H2TLSSession >> initialize [

	super initialize.
	isEstablished := hasEnded := false.
	received := H2TLSRecordCount new
]

{ #category : 'initialization' }
H2TLSSession >> initializeContext: anH2TLSContext [

	| problem |
	self initialize.
	context := anH2TLSContext.
	problem := H2OpenSSLLibrary critical: [ self open ].
	problem ifNotNil: [
			self free.
			H2TLSError signal: problem ]
]

{ #category : 'testing' }
H2TLSSession >> isEstablished [
	"Whether the handshake is finished."

	^ isEstablished
]

{ #category : 'testing' }
H2TLSSession >> isFree [
	"Whether the memory of OpenSSL has been given back"

	^ handle isNil or: [ handle isFree ]
]

{ #category : 'private' }
H2TLSSession >> isProtocolRefusal: error [
	"Whether the handshake failed because the two sides speak no common protocol."

	^ self subclassResponsibility
]

{ #category : 'private' }
H2TLSSession >> open [
	"Answers what is wrong, or nil. Signals no error, for OpenSSL is held meanwhile."

	self crypto clearErrors.
	handle := H2OpenSSLHandle
		          on: (self ssl newConnection: context address)
		          library: self ssl
		          freeSelector: #freeConnection:
		          owner: self.
	handle isFree ifTrue: [ ^ 'OpenSSL opens no connection: ' , self crypto firstErrorText ].
	input := self crypto newMemory.
	output := self crypto newMemory.
	self ssl setInput: input output: output connection: handle address.
	(input isNull or: [ output isNull ]) ifTrue: [ ^ 'OpenSSL has no memory left' ].
	^ self prepareSide
]

{ #category : 'network' }
H2TLSSession >> outputSize [
	"How many bytes wait to be sent."

	^ H2OpenSSLLibrary critical: [
			  handle isFree
				  ifTrue: [ 0 ]
				  ifFalse: [ self crypto pendingCountOf: output ] ]
]

{ #category : 'accessing' }
H2TLSSession >> peerCertificate [
	"What the other side has shown, an H2TLSCertificate, or nil. Ask once the handshake is finished. It has been checked then, unless the settings of a client accept any certificate."

	^ self whileOpen: [ :address |
			  | session certificate |
			  session := self ssl sessionOf: address.
			  certificate := session isNull
				                 ifTrue: [ session ]
				                 ifFalse: [ self ssl certificateOfSession: session ].
			  certificate isNull ifFalse: [ H2TLSCertificate at: certificate ] ]
]

{ #category : 'private' }
H2TLSSession >> prepareSide [
	"What only one side needs. Answers what is wrong, or nil."

	^ nil
]

{ #category : 'private' }
H2TLSSession >> protocolFailure [

	^ self subclassResponsibility
]

{ #category : 'network' }
H2TLSSession >> receive: aByteArray count: count [

	received add: aByteArray size: count.
	self whileOpen: [ :address | self crypto write: input from: aByteArray count: count ]
]

{ #category : 'private' }
H2TLSSession >> refusalText: verifyResult [
	"Why the certificate of the other side is refused."

	^ self subclassResponsibility
]

{ #category : 'handshake' }
H2TLSSession >> secondsToWait: aNumber [
	"How long the next step of the handshake may take. OpenSSL never waits."

	
]

{ #category : 'private' }
H2TLSSession >> ssl [

	^ H2LibSSL uniqueInstance
]

{ #category : 'network' }
H2TLSSession >> takeOutputInto: aByteArray [
	"Answers how many bytes there are now to be sent."

	^ H2OpenSSLLibrary critical: [
			  handle isFree
				  ifTrue: [ 0 ]
				  ifFalse: [ (self crypto read: output into: aByteArray count: aByteArray size) max: 0 ] ]
]

{ #category : 'accessing' }
H2TLSSession >> version [
	"The version of TLS as OpenSSL names it."

	^ self whileOpen: [ :address | self ssl versionOf: address ]
]

{ #category : 'constants' }
H2TLSSession >> wantsRead [
	"SSL_ERROR_WANT_READ"

	^ 2
]

{ #category : 'private' }
H2TLSSession >> whileOpen: aBlock [
	"Gives the block the address of the SSL. The error is signaled when OpenSSL is free again: what handles it can take long."

	| isOpen result |
	result := H2OpenSSLLibrary critical: [
			          isOpen := handle isFree not.
			          isOpen ifTrue: [ aBlock value: handle address ] ].
	isOpen ifFalse: [ H2TransportError signal: 'The connection is closed' ].
	^ result
]
