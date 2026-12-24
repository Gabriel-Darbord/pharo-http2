"
I say that a header block is wrong, or that a header cannot be written in one.

	[ HPACKDecoder new decode: #[ 16r80 ] ]
		on: HPACKError
		do: [ :error | error messageText ]

A decoder that signaled me may have lost its place in the headers of the connection. HTTP/2 ends the connection then. HPACKListTooLarge is the exception to it.
"
Class {
	#name : 'HPACKError',
	#superclass : 'Error',
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}
