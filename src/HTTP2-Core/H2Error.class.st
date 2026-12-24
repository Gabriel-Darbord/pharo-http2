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
