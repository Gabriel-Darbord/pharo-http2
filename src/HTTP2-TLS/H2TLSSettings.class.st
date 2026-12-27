"
I say which certificate one side of TLS shows. My subclasses are the two sides, H2ClientTLSSettings and H2ServerTLSSettings.

	settings certificateFile: 'server.pem' keyFile: 'server.key'.
	settings certificateFile: 'server.pem' keyFile: 'server.key' secret: (H2TLSSecret from: password).
	settings certificatePem: aString keyPem: anotherString

All is PEM. I read the files when they are first needed, and again when one of them has changed. So a certificate can be renewed while the image runs.

I never show the password of a key. The password of certificateFile:keyFile:password: stays in the image, and in the file of an image that is saved. That of an H2TLSSecret does not, and neither does a key from memory: they are in the memory of OpenSSL, and have to be given again when the image has started.

- certificateFile, keyFile, keyPassword: what I was given, for who asks. nil when it came from memory;
- certificate: the certificate of this side, then those between it and its authority, an H2TLSPem;
- key: an H2TLSKeyFile or an H2TLSPrivateKey;
- context: what I made of them;
- changeCount: how often a message has changed me.
"
Class {
	#name : 'H2TLSSettings',
	#superclass : 'Object',
	#instVars : [
		'certificateFile',
		'keyFile',
		'keyPassword',
		'certificate',
		'key',
		'context',
		'changeCount'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'accessing' }
H2TLSSettings >> certificate [
	"An H2TLSPem, or nil. The certificate of this side comes first."

	^ certificate
]

{ #category : 'private' }
H2TLSSettings >> certificate: anH2TLSPemOrNil key: aKeyOrNil [

	certificate := anH2TLSPemOrNil.
	key := aKeyOrNil.
	self forgetContext
]

{ #category : 'accessing' }
H2TLSSettings >> certificateFile [

	^ certificateFile
]

{ #category : 'accessing' }
H2TLSSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString [
	"The first file holds the certificate of this side, then those between it and its authority. The key can be in the same file, and the second argument is then nil."

	self certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: nil
]

{ #category : 'accessing' }
H2TLSSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"For a key that is encrypted. The password stays in the image. An H2TLSSecret does not, see #certificateFile:keyFile:secret:."

	self
		certificateFile: aFileReferenceOrString
		keyFile: anotherFileReferenceOrString
		secret: (aStringOrNil ifNotNil: [ H2TLSPassword from: aStringOrNil ]).
	keyPassword := aStringOrNil
]

{ #category : 'accessing' }
H2TLSSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString secret: aSecretOrNil [
	"For a key that is encrypted, with an H2TLSSecret that knows its password. No saved image and no log has it then. After the image was started again, it has to be given again."

	certificateFile := aFileReferenceOrString.
	keyFile := anotherFileReferenceOrString.
	keyPassword := nil.
	self
		certificate: (certificateFile ifNotNil: [ H2TLSPem file: certificateFile ])
		key: (self keyFile ifNotNil: [ :file | H2TLSKeyFile file: file password: aSecretOrNil ])
]

{ #category : 'accessing' }
H2TLSSettings >> certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray [
	"The text of the certificate and of the key, for example from a vault."

	self certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: nil
]

{ #category : 'accessing' }
H2TLSSettings >> certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: aStringOrNil [
	"The password is nil for a key that is not encrypted. An image that is saved holds neither the key nor the password, so give them again when the image has started."

	certificateFile := keyFile := keyPassword := nil.
	self
		certificate: (H2TLSPem bytes: aStringOrByteArray)
		key: (H2TLSPrivateKey fromPem: anotherStringOrByteArray password: aStringOrNil)
]

{ #category : 'accessing' }
H2TLSSettings >> changeCount [
	"How often a message has changed me. A file that changes does not count."

	^ changeCount
]

{ #category : 'accessing' }
H2TLSSettings >> context [
	"Reading the authorities of the system takes longer than a small request. So a context serves all connections, as long as its files stay the same and the image is not started again."

	| stamps current |
	stamps := self fileStamps.
	current := context.
	(current isNotNil and: [ current isUsableWith: stamps ]) ifTrue: [ ^ current ].
	^ context := self newContext: stamps
]

{ #category : 'private' }
H2TLSSettings >> fileStamps [
	"What changes when a file does, or when a message gives me another certificate."

	^ {
		  (certificate ifNotNil: [ certificate stamp ]).
		  (key ifNotNil: [ key stamp ]) }
]

{ #category : 'private' }
H2TLSSettings >> forgetContext [

	context := nil.
	changeCount := changeCount + 1
]

{ #category : 'initialization' }
H2TLSSettings >> initialize [

	super initialize.
	changeCount := 0
]

{ #category : 'accessing' }
H2TLSSettings >> key [
	"An H2TLSKeyFile, an H2TLSPrivateKey, or nil."

	^ key
]

{ #category : 'accessing' }
H2TLSSettings >> keyFile [
	"Without a file of its own, the key is looked for in the file of the certificate."

	^ keyFile ifNil: [ certificateFile ]
]

{ #category : 'accessing' }
H2TLSSettings >> keyPassword [
	"nil when an H2TLSSecret has it."

	^ keyPassword
]

{ #category : 'private' }
H2TLSSettings >> newContext: stamps [

	^ self subclassResponsibility
]

{ #category : 'accessing' }
H2TLSSettings >> openContext [
	"A new one, for which everything is read again. Signals H2TLSError when something cannot be used."

	^ self newContext: self fileStamps
]
