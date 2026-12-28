"
I carry the bytes of one connection. One process reads from me while another one writes.

My subclasses say how: H2SocketTransport over TCP, H2TLSTransport over TLS.

Reading never waits: #receiveInto:startingAt: answers how many bytes were there. #waitForInput: waits until there can be some, or for a time, and #wakeReader ends that wait. When there is nothing to read and #isOpen is false, nothing more comes.

- taken: since when the network takes too little of what is sent.
"
Class {
	#name : 'H2Transport',
	#superclass : 'Object',
	#instVars : [
		'taken'
	],
	#category : 'HTTP2-Transport-Transport',
	#package : 'HTTP2-Transport',
	#tag : 'Transport'
}

{ #category : 'accessing' }
H2Transport >> applicationProtocol [
	"What both sides have agreed to speak in the TLS handshake (ALPN), such as h2. nil when they have not said it. Ask when I am prepared."

	^ nil
]

{ #category : 'closing' }
H2Transport >> close [
	"Ends the connection so that the other side still gets the last bytes."

	self subclassResponsibility
]

{ #category : 'closing' }
H2Transport >> closeAtOnce [
	"For another side that only learns from the end of the connection that nothing more comes. It still gets my last bytes, unless it goes on sending."

	self close
]

{ #category : 'closing' }
H2Transport >> closeSoon [
	"The other side has said that it leaves, so it needs less time for my last bytes."

	self close
]

{ #category : 'accessing' }
H2Transport >> description [
	"What protects the bytes, for people."

	^ 'no TLS'
]

{ #category : 'closing' }
H2Transport >> destroy [
	"Ends the connection at once."

	self subclassResponsibility
]

{ #category : 'initialization' }
H2Transport >> initialize [

	super initialize.
	taken := H2Progress new
]

{ #category : 'testing' }
H2Transport >> isOpen [
	"Whether something can still come."

	self subclassResponsibility
]

{ #category : 'testing' }
H2Transport >> isSecure [

	^ false
]

{ #category : 'accessing' }
H2Transport >> peerAddress [
	"The address of the other side as a String, or nil when it is not known."

	^ self remoteAddress ifNotNil: [ :address | NetNameResolver stringFromAddress: address ]
]

{ #category : 'accessing' }
H2Transport >> peerCertificate [
	"What the other side has shown to say who it is, an H2TLSCertificate, or nil. Ask when I am prepared."

	^ nil
]

{ #category : 'opening' }
H2Transport >> prepare [
	"Does the next step that is needed before the first byte can be sent. Answers whether nothing is left to do, and never waits. The process that reads sends it until then."

	^ true
]

{ #category : 'receiving' }
H2Transport >> receiveInto: aByteArray startingAt: anInteger [
	"Answers how many bytes were there. Never waits."

	self subclassResponsibility
]

{ #category : 'accessing' }
H2Transport >> remoteAddress [
	"The address of the other side as Pharo and Zinc have it, or nil when it is not known. I know it even when I am closed."

	^ nil
]

{ #category : 'sending' }
H2Transport >> send: aByteArray count: count within: seconds [
	"Sends the first bytes. Waits until the network has taken all of them, and signals H2TransportError when it takes too little for so long."

	self subclassResponsibility
]

{ #category : 'accessing' }
H2Transport >> stallBytes: anInteger [
	"How many bytes the network has to take before the time for sending begins again."

	taken least: anInteger
]

{ #category : 'accessing' }
H2Transport >> takenAt [
	"When the network took enough bytes of mine for the last time, on the clock of milliseconds."

	^ taken at
]

{ #category : 'receiving' }
H2Transport >> waitForInput: milliseconds [
	"Waits until there may be something to read, for this time at most. It can end earlier without a reason."

	self subclassResponsibility
]

{ #category : 'receiving' }
H2Transport >> wakeReader [
	"Ends the wait of the process that reads."

	self subclassResponsibility
]
