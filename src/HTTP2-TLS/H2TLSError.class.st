"
I say that TLS failed: the certificate of the server is refused, one of the two sides ends the handshake, or a setting cannot be used. My message says what is wrong.

	[ (H2Client to: 'https://example.com') get: '/' ]
		on: H2TLSError
		do: [ :error | error messageText ]
"
Class {
	#name : 'H2TLSError',
	#superclass : 'H2TransportError',
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}
