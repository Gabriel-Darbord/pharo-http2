"
I say where OpenSSL finds certificates or a key in the PEM format, the text with lines such as -----BEGIN CERTIFICATE-----.

	pem := H2TLSPem file: 'server.pem'.
	pem := H2TLSPem bytes: aStringOrByteArray.
	pem obstacle. ""nil, or why it cannot be read""
	pem stamp ""changes when what I hold changes""

I am abstract. H2TLSPemFile is read each time, and H2TLSPemBytes is in the memory of the image.
"
Class {
	#name : 'H2TLSPem',
	#superclass : 'Object',
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSPem class >> bytes: aStringOrByteArray [

	^ H2TLSPemBytes new setText: aStringOrByteArray asString
]

{ #category : 'instance creation' }
H2TLSPem class >> file: aFileReferenceOrString [

	^ H2TLSPemFile new setFile: aFileReferenceOrString asFileReference
]

{ #category : 'private' }
H2TLSPem >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'reading' }
H2TLSPem >> newBIO [
	"A BIO from which OpenSSL reads me, or null. Who asks holds OpenSSL, and frees the BIO."

	^ self subclassResponsibility
]

{ #category : 'testing' }
H2TLSPem >> obstacle [
	"Why I cannot be read at all, or nil. OpenSSL finds everything else."

	^ nil
]

{ #category : 'accessing' }
H2TLSPem >> origin [
	"For the text of an error, after 'read from'"

	^ self subclassResponsibility
]

{ #category : 'accessing' }
H2TLSPem >> stamp [
	"Two stamps are equal when nothing has changed between them."

	^ self subclassResponsibility
]
