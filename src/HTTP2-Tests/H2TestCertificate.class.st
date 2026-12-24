"
I am a certificate and its key, made for one test in a directory of its own. Nothing here is a secret, and nobody else trusts my authorities.

	authority := H2TestCertificate authorityIn: aDirectory.
	server := authority issueFor: 'DNS:localhost,IP:127.0.0.1'.
	server file. ""PEM""
	server keyFile.
	expired := authority issueFor: 'DNS:localhost' from: -2 days to: -1 day
"
Class {
	#name : 'H2TestCertificate',
	#superclass : 'Object',
	#instVars : [
		'certificate',
		'key',
		'directory',
		'name'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestCertificate class >> authorityExtension [
	"The number of basicConstraints in OpenSSL, and its value"

	^ 87 -> 'critical,CA:TRUE'
]

{ #category : 'instance creation' }
H2TestCertificate class >> authorityIn: aFileReference [

	^ self new
		  makeIn: aFileReference
		  issuer: nil
		  extension: self authorityExtension
		  from: -1 day
		  to: 1 day;
		  yourself
]

{ #category : 'instance creation' }
H2TestCertificate class >> namesExtension: aString [
	"The number of subjectAltName, and its value"

	^ 85 -> aString
]

{ #category : 'private' }
H2TestCertificate >> addExtension: anAssociation [

	| extension |
	extension := self crypto newExtension: anAssociation key value: anAssociation value.
	self crypto
		addExtension: extension to: certificate address;
		freeExtension: extension
]

{ #category : 'accessing' }
H2TestCertificate >> certificateAddress [

	^ certificate address
]

{ #category : 'private' }
H2TestCertificate >> crypto [

	^ H2TestLibCrypto uniqueInstance
]

{ #category : 'accessing' }
H2TestCertificate >> file [
	"The certificate"

	^ directory / (name , '.pem')
]

{ #category : 'issuing' }
H2TestCertificate >> issueFor: aString [
	"The names are written as OpenSSL wants them: DNS:localhost,IP:127.0.0.1"

	^ self issueFor: aString from: -1 day to: 1 day
]

{ #category : 'issuing' }
H2TestCertificate >> issueFor: aString from: aDuration to: anotherDuration [
	"Both are counted from now."

	^ self class new
		  makeIn: directory
		  issuer: self
		  extension: (self class namesExtension: aString)
		  from: aDuration
		  to: anotherDuration;
		  yourself
]

{ #category : 'accessing' }
H2TestCertificate >> keyAddress [

	^ key address
]

{ #category : 'accessing' }
H2TestCertificate >> keyFile [

	^ directory / (name , '.key')
]

{ #category : 'accessing' }
H2TestCertificate >> keyFileWithPassword: aString [
	"The key, encrypted"

	| file |
	file := directory / (name , '-encrypted.key').
	self writeOn: file by: [ :bio |
			self crypto
				writeKey: key address
				to: bio
				cipher: self crypto keyCipher
				password: aString utf8Encoded
				size: aString utf8Encoded size ].
	^ file
]

{ #category : 'private' }
H2TestCertificate >> makeIn: aFileReference issuer: aCertificateOrNil extension: anAssociation from: aDuration to: anotherDuration [
	"Without an issuer, I sign myself."

	| address signer |
	directory := aFileReference.
	name := UUID new asString.
	key := self own: self crypto newKey freeSelector: #freeKey:.
	address := self crypto newCertificate.
	certificate := self own: address freeSelector: #freeCertificate:.
	signer := aCertificateOrNil ifNil: [ self ].
	self crypto
		setVersion: 2 certificate: address;
		setNumber: (self crypto serialNumberOf: address) to: (SharedRandom globalGenerator nextInteger: 16r3FFFFFFF);
		setTime: (self crypto startOf: address) secondsFromNow: aDuration asSeconds;
		setTime: (self crypto endOf: address) secondsFromNow: anotherDuration asSeconds;
		setKey: key address certificate: address;
		addCommonName: name utf8Encoded size: name size to: (self crypto subjectOf: address);
		setIssuer: (self crypto subjectOf: signer certificateAddress) certificate: address.
	self addExtension: anAssociation.
	self crypto sign: address with: signer keyAddress.
	self
		writeOn: self file by: [ :bio | self crypto writeCertificate: address to: bio ];
		writeOn: self keyFile by: [ :bio |
				self crypto
					writeKey: key address
					to: bio
					cipher: ExternalAddress null
					password: ExternalAddress null
					size: 0 ]
]

{ #category : 'private' }
H2TestCertificate >> own: anExternalAddress freeSelector: aSelector [

	^ H2OpenSSLHandle
		  on: anExternalAddress
		  library: self crypto
		  freeSelector: aSelector
		  owner: self
]

{ #category : 'private' }
H2TestCertificate >> writeOn: aFileReference by: aBlock [
	"The block writes on the BIO that it is given."

	| bio bytes |
	bio := self crypto newMemory.
	aBlock value: bio.
	bytes := ByteArray new: (self crypto pendingCountOf: bio).
	self crypto
		read: bio into: bytes count: bytes size;
		freeBIO: bio.
	aFileReference binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ]
]
