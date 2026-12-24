"
I carry the bytes of one connection. One process reads from me while another one writes.

My subclasses say how: H2SocketTransport over TCP, H2TLSTransport over TLS.

Reading never waits: #receiveInto:startingAt: answers how many bytes were there. #waitForInput: waits until there can be some, or for a time, and #wakeReader ends that wait. When there is nothing to read and #isOpen is false, nothing more comes.
"
Class {
	#name : 'H2Transport',
	#superclass : 'Object',
	#instVars : [
		'takenAt'
	],
	#category : 'HTTP2-Core-Transport',
	#package : 'HTTP2-Core',
	#tag : 'Transport'
}

{ #category : 'closing' }
H2Transport >> close [
	"Ends the connection so that the other side still gets the last bytes."

	self subclassResponsibility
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
	takenAt := Time millisecondClockValue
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
	"Sends the first bytes. Waits until the network has taken all of them, and signals H2TransportError when it takes nothing for so long."

	self subclassResponsibility
]

{ #category : 'accessing' }
H2Transport >> takenAt [
	"When the network took bytes of mine for the last time, on the clock of milliseconds."

	^ takenAt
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
