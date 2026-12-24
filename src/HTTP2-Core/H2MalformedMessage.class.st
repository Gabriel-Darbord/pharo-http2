"
I say that the headers of a request or of an answer break a rule of RFC 9113, 8.2 or 8.3. When they came from the other side, their stream ends with PROTOCOL_ERROR. When they are our own, they are not sent.
"
Class {
	#name : 'H2MalformedMessage',
	#superclass : 'H2Error',
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}
