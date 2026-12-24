"
I read the certificate authorities that Windows trusts.

	H2WindowsCertificateStore uniqueInstance rootsDo: [ :pointerHolder :size | ... ]

Each certificate comes as the address of its bytes (DER), in a ByteArray as a function of OpenSSL wants it, and as their number. The bytes are gone after the block.

Windows fetches an authority from Microsoft when a program of its own first needs it. I only see those that are there already.
"
Class {
	#name : 'H2WindowsCertificateStore',
	#superclass : 'FFILibrary',
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'private' }
H2WindowsCertificateStore >> closeStore: store flags: flags [

	^ self ffiCall: #( int CertCloseStore #( void * store , uint flags ) )
]

{ #category : 'accessing' }
H2WindowsCertificateStore >> libraryName [

	^ 'crypt32.dll'
]

{ #category : 'constants' }
H2WindowsCertificateStore >> nameOfRoots [
	"ROOT in UTF-16, with its end"

	^ #[ 82 0 79 0 79 0 84 0 0 0 ]
]

{ #category : 'private' }
H2WindowsCertificateStore >> nextIn: store after: certificate [

	^ self ffiCall: #( void * CertEnumCertificatesInStore #( void * store , void * certificate ) )
]

{ #category : 'private' }
H2WindowsCertificateStore >> openStore: provider named: name [

	^ self ffiCall: #( void * CertOpenSystemStoreW #( size_t provider , void * name ) )
]

{ #category : 'enumerating' }
H2WindowsCertificateStore >> rootsDo: aBlock [
	"A CERT_CONTEXT starts with the encoding, the address of the bytes and their number. The first two take 8 bytes each. Asking for the next one frees the one before."

	| store certificate |
	store := self openStore: 0 named: self nameOfRoots.
	store isNull ifTrue: [ ^ self ].
	certificate := ExternalAddress null.
	[ (certificate := self nextIn: store after: certificate) isNull ] whileFalse: [
		aBlock value: (certificate copyFrom: 9 to: 16) value: (certificate unsignedLongAt: 17) ].
	self closeStore: store flags: 0
]
