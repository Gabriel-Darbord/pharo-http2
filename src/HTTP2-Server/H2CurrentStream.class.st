"
While a handler of an H2Server runs, my value is the H2ServerStream of its request. It gives a handler what a ZnRequest cannot: the trailers of both sides. Elsewhere I am nil.

	(H2Server startOn: 8080) onRequest: [ :request |
		H2CurrentStream value trailersToSend: [ { 'x-size' -> request contentLength } ].
		ZnResponse ok: (ZnEntity text: 'Hello') ]
"
Class {
	#name : 'H2CurrentStream',
	#superclass : 'DynamicVariable',
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}
