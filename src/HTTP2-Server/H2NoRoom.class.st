"
I say that the bodies of all running requests together hold more bytes than the server allows, or those of one connection. See H2ServerLimits>>#maximumBodyBytes and #maximumConnectionBodyBytes. The client gets 503 Service Unavailable.

	[ H2NoRoom signal ] on: H2NoRoom do: [ :error | error messageText ]
"
Class {
	#name : 'H2NoRoom',
	#superclass : 'H2Error',
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'accessing' }
H2NoRoom >> messageText [

	^ messageText ifNil: [ 'The requests of the server hold too many bytes' ]
]
