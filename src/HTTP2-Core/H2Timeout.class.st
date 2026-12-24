"
I say that the other side took too long.

	[ client get: '/' ]
		on: H2Timeout
		do: [ :error | error messageText ]

H2Client>>#timeout: and #timeLimit: say how long that is.
"
Class {
	#name : 'H2Timeout',
	#superclass : 'H2StreamEnded',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'testing' }
H2Timeout >> mayBeRepeated [
	"The time is over."

	^ false
]
