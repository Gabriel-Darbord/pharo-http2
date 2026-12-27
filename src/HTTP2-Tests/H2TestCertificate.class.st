"
I am a certificate and its key, made for one test in a directory of its own. Nothing here is a secret, and nobody else trusts my authorities.

	authority := H2TestCertificate authorityIn: aDirectory.
	server := authority issueFor: 'DNS:localhost,IP:127.0.0.1'.
	server file. ""PEM""
	server keyFile.
	expired := authority issueFor: 'DNS:localhost' from: -2 days to: -1 day.
	client := authority issueNamed: 'billing' extensions: { H2TestCertificate clientOnlyExtension }.
	intermediate := authority issueAuthority.
	(intermediate issueFor: 'DNS:localhost') fileWith: { intermediate }
"
Class {
	#name : 'H2TestCertificate',
	#superclass : 'Object',
	#instVars : [
		'certificate',
		'key',
		'directory',
		'name',
		'commonName'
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
		  extensions: { self authorityExtension }
		  from: -1 day
		  to: 1 day;
		  yourself
]

{ #category : 'instance creation' }
H2TestCertificate class >> clientOnlyExtension [

	^ 126 -> 'clientAuth'
]

{ #category : 'instance creation' }
H2TestCertificate class >> namesExtension: aString [
	"The number of subjectAltName, and its value"

	^ 85 -> aString
]

{ #category : 'instance creation' }
H2TestCertificate class >> serverOnlyExtension [
	"The number of extendedKeyUsage, and its value"

	^ 126 -> 'serverAuth'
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

{ #category : 'initialization' }
H2TestCertificate >> commonName: aString [

	commonName := aString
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

{ #category : 'accessing' }
H2TestCertificate >> fileWith: aCollection [
	"My certificate, then those of the collection, as a server shows them"

	| chain |
	chain := directory / (name , '-chain.pem').
	chain writeStreamDo: [ :out |
			out nextPutAll: self file contents.
			aCollection do: [ :each | out nextPutAll: each file contents ] ].
	^ chain
]

{ #category : 'issuing' }
H2TestCertificate >> issueAuthority [
	"One between me and others"

	^ self issueNamed: 'intermediate' extensions: { self class authorityExtension }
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
		  extensions: { (self class namesExtension: aString) }
		  from: aDuration
		  to: anotherDuration;
		  yourself
]

{ #category : 'issuing' }
H2TestCertificate >> issueNamed: aString extensions: associations [
	"The name is the CN of the subject."

	^ self class new
		  commonName: aString;
		  makeIn: directory
		  issuer: self
		  extensions: associations
		  from: -1 day
		  to: 1 day;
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
H2TestCertificate >> makeIn: aFileReference issuer: aCertificateOrNil extensions: associations from: aDuration to: anotherDuration [
	"Without an issuer, I sign myself."

	| address signer subject |
	directory := aFileReference.
	name := UUID new asString.
	subject := (commonName ifNil: [ name ]) utf8Encoded.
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
		addCommonName: subject size: subject size to: (self crypto subjectOf: address);
		setIssuer: (self crypto subjectOf: signer certificateAddress) certificate: address.
	associations do: [ :each | self addExtension: each ].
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
