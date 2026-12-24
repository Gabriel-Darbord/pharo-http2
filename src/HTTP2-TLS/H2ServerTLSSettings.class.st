"
I say which certificate a server shows. An H2Server with TLS has one of me.

	settings := H2ServerTLSSettings new
		            certificateFile: 'server.pem' keyFile: 'server.key' password: 'secret';
		            yourself.
	server := (H2Server on: 8443)
		          tlsSettings: settings;
		          yourself

When the files have changed but cannot be used, for example because only one of the two is new yet, I go on with what I had read before.
"
Class {
	#name : 'H2ServerTLSSettings',
	#superclass : 'H2TLSSettings',
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'accessing' }
H2ServerTLSSettings >> context [
	"The files of a certificate are not renewed in one step, and the clients must not notice it."

	| before |
	before := context.
	^ [ super context ]
		  on: H2TLSError
		  do: [ :error |
				  (before isNil or: [ before isFree ]) ifTrue: [ error pass ].
				  before ]
]

{ #category : 'private' }
H2ServerTLSSettings >> newContext: stamps [

	certificateFile ifNil: [ H2TLSError signal: 'A server needs a certificate' ].
	^ H2ServerTLSContext settings: self stamps: stamps
]
