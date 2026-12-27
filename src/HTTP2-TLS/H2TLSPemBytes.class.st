"
I am PEM in memory, for example from a vault. I hold certificates, which are no secret.

	H2TLSPem bytes: aStringOrByteArray

The text can also have a key, as many files do. I keep only the certificates of it, so that no key stays in the image. See H2TLSPrivateKey for the key.
"
Class {
	#name : 'H2TLSPemBytes',
	#superclass : 'H2TLSPem',
	#instVars : [
		'bytes'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'private' }
H2TLSPemBytes >> certificatesIn: aString [
	"From each line that begins a certificate to the line that ends it, or that begins something else. One without an end stays without it, and OpenSSL refuses it."

	| isCertificate |
	isCertificate := false.
	^ String streamContents: [ :out |
			  aString linesDo: [ :line |
					  (line includesSubstring: '-----BEGIN ') ifTrue: [ isCertificate := line includesSubstring: 'CERTIFICATE-----' ].
					  isCertificate ifTrue: [
							  out
								  nextPutAll: line;
								  lf ].
					  (line includesSubstring: '-----END ') ifTrue: [ isCertificate := false ] ] ]
]

{ #category : 'reading' }
H2TLSPemBytes >> newBIO [

	^ self crypto newMemoryWith: bytes
]

{ #category : 'accessing' }
H2TLSPemBytes >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
H2TLSPemBytes >> setText: aString [

	bytes := (self certificatesIn: aString) asByteArray
]

{ #category : 'accessing' }
H2TLSPemBytes >> stamp [

	^ bytes
]
