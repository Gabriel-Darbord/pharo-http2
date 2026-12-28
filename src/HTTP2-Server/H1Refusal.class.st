"
I say that a request over HTTP/1.1 cannot be read, or is too large. The client gets my status as the whole answer. Then the connection ends, for nobody knows where the next request would begin.

	H1Refusal status: 400 text: 'The request names no host'

- status: the number of the answer.

"
Class {
	#name : 'H1Refusal',
	#superclass : 'H2Error',
	#instVars : [
		'status'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'signaling' }
H1Refusal class >> status: anInteger text: aString [

	^ self new
		  status: anInteger;
		  signal: aString
]

{ #category : 'accessing' }
H1Refusal >> status [

	^ status
]

{ #category : 'accessing' }
H1Refusal >> status: anInteger [

	status := anInteger
]
