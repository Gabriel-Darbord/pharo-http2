"
I am the superclass of all errors that this library signals to its users.

	[ client get: '/' ]
		on: H2Error
		do: [ :error | error messageText ]
"
Class {
	#name : 'H2Error',
	#superclass : 'Error',
	#category : 'HTTP2-Transport-Errors',
	#package : 'HTTP2-Transport',
	#tag : 'Errors'
}

{ #category : 'testing' }
H2Error >> needsHTTP11 [
	"Whether the other side has told that HTTP/1.1 would do."

	^ false
]

{ #category : 'signaling' }
H2Error >> signalAgain [
	"An error can be told to several processes, and an exception is signaled once. So each of them gets a copy."

	^ self class signal: messageText
]
