"
I tell who the other side of a connection is, by the certificate that it has shown. The handshake has checked it before anybody gets me: an authority that the server trusts has signed it, and it was valid at that moment.

	certificate := H2CurrentStream value clientCertificate.
	certificate subject. ""'CN=billing,O=Example'""
	certificate dnsNames ""#('billing.example.com')""

- subject is the text of RFC 2253, with the most specific part first. A character outside ASCII is written as its bytes, \C3\A9.
- alternativeNames has associations such as #dns -> 'billing.example.com', in the order of the certificate. dnsNames, uris, emailAddresses and ipAddresses choose from them. An address is a ByteArray of 4 or 16 bytes. Other kinds of names are left out.
- fingerprint is the SHA-256 of the whole certificate, 64 digits in lower case.
- bytes is the certificate itself (DER), for everything else.

A name is only worth as much as the authority that signed it. When you trust an authority that signs for others too, check the name and not only that there is a certificate.

I am a plain object, and need OpenSSL no more once I am made.
"
Class {
	#name : 'H2TLSCertificate',
	#superclass : 'Object',
	#instVars : [
		'subject',
		'alternativeNames',
		'fingerprint',
		'bytes'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSCertificate class >> at: anExternalAddress [
	"An X509 of OpenSSL. Who asks holds OpenSSL."

	^ self new readFrom: anExternalAddress
]

{ #category : 'constants' }
H2TLSCertificate class >> kindsOfNames [
	"The kinds that I know, by their number in a GENERAL_NAME: rfc822Name, dNSName, uniformResourceIdentifier and iPAddress (RFC 5280, 4.2.1.6)"

	^ {
		  (1 -> #email).
		  (2 -> #dns).
		  (6 -> #uri).
		  (7 -> #ip) } asDictionary
]

{ #category : 'accessing' }
H2TLSCertificate >> alternativeNames [
	"Associations of a kind, #dns, #uri, #email or #ip, and a name"

	^ alternativeNames
]

{ #category : 'accessing' }
H2TLSCertificate >> bytes [
	"The whole certificate (DER)"

	^ bytes
]

{ #category : 'private' }
H2TLSCertificate >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'initialization' }
H2TLSCertificate >> dataOf: string [

	| size |
	size := self crypto sizeOfString: string.
	^ size = 0
		  ifTrue: [ #[  ] ]
		  ifFalse: [ (self crypto dataOfString: string) copyFrom: 1 to: size ]
]

{ #category : 'initialization' }
H2TLSCertificate >> digestOf: address [

	| digest |
	digest := ByteArray new: 32.
	self crypto digestOf: address method: self crypto sha256 into: digest.
	^ digest hex
]

{ #category : 'accessing' }
H2TLSCertificate >> dnsNames [

	^ self namesOfKind: #dns
]

{ #category : 'accessing' }
H2TLSCertificate >> emailAddresses [

	^ self namesOfKind: #email
]

{ #category : 'accessing' }
H2TLSCertificate >> fingerprint [
	"The SHA-256 of the certificate, 64 digits in lower case"

	^ fingerprint
]

{ #category : 'accessing' }
H2TLSCertificate >> ipAddresses [
	"Each a ByteArray, of 4 bytes or of 16"

	^ self namesOfKind: #ip
]

{ #category : 'initialization' }
H2TLSCertificate >> nameAt: address [
	"An association, or nil for a kind that I do not know. A name can hold any byte, a zero too, so its size counts."

	| typeHolder value |
	typeHolder := ByteArray new: 4.
	value := self crypto valueOfName: address typeInto: typeHolder.
	^ self class kindsOfNames
		  at: (typeHolder unsignedLongAt: 1)
		  ifPresent: [ :kind |
				  | data |
				  data := self dataOf: value.
				  kind -> (kind = #ip
					   ifTrue: [ data ]
					   ifFalse: [ data asString ]) ]
		  ifAbsent: [ nil ]
]

{ #category : 'initialization' }
H2TLSCertificate >> namesOf: address [

	| names |
	names := self crypto extension: self subjectAlternativeName of: address.
	names isNull ifTrue: [ ^ #(  ) ].
	^ [
		  ((0 to: (self crypto sizeOfStack: names) - 1) collect: [ :index | self nameAt: (self crypto stack: names at: index) ])
			  reject: [ :each | each isNil ] ] ensure: [ self crypto freeNames: names ]
]

{ #category : 'private' }
H2TLSCertificate >> namesOfKind: aSymbol [

	^ alternativeNames select: [ :each | each key = aSymbol ] thenCollect: [ :each | each value ]
]

{ #category : 'printing' }
H2TLSCertificate >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: subject;
		nextPut: $)
]

{ #category : 'initialization' }
H2TLSCertificate >> readFrom: address [

	subject := (self crypto bytesWrittenBy: [ :bio |
		            self crypto writeName: (self crypto subjectOf: address) to: bio flags: self rfc2253 ]) asString.
	bytes := self crypto bytesWrittenBy: [ :bio | self crypto writeDerOf: address to: bio ].
	fingerprint := self digestOf: address.
	alternativeNames := self namesOf: address.
	self crypto clearErrors
]

{ #category : 'constants' }
H2TLSCertificate >> rfc2253 [
	"XN_FLAG_RFC2253"

	^ 16r1110317
]

{ #category : 'accessing' }
H2TLSCertificate >> subject [
	"Whom the certificate is for, as in RFC 2253: 'CN=billing,O=Example'. Empty when only the alternative names say it."

	^ subject
]

{ #category : 'constants' }
H2TLSCertificate >> subjectAlternativeName [
	"NID_subject_alt_name"

	^ 85
]

{ #category : 'accessing' }
H2TLSCertificate >> uris [
	"For example the identity of a service in SPIFFE"

	^ self namesOfKind: #uri
]
