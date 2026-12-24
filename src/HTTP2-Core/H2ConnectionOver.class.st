"
I take the process that reads a connection out of its wait, when nothing more has to be read. Nobody outside of the connection sees me.
"
Class {
	#name : 'H2ConnectionOver',
	#superclass : 'Notification',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'ending' }
H2ConnectionOver >> endConnection: aConnection [
	"It ends already."

	
]
