"
I am the superclass of all errors that this library signals to its users.

	[ client get: '/' ]
		on: H2Error
		do: [ :error | error messageText ]
"
Class {
	#name : 'H2Error',
	#superclass : 'Error',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'signaling' }
H2Error >> signalAgain [
	"An error can be told to several processes, and an exception is signaled once. So each of them gets a copy."

	^ self class signal: messageText
]
