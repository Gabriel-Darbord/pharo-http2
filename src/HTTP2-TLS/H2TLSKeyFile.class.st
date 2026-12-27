"
I am the key of a certificate, in a PEM file. OpenSSL reads the file each time a context needs the key, and nothing of it comes into the image.

	H2TLSKeyFile file: 'server.key' password: (H2TLSSecret from: 'its password')

The password is an H2TLSSecret or an H2TLSPassword, and nil when the key is not encrypted. H2TLSPrivateKey has the same messages, for a key that is given from memory.
"
Class {
	#name : 'H2TLSKeyFile',
	#superclass : 'Object',
	#instVars : [
		'pem',
		'password'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSKeyFile class >> file: aFileReferenceOrString password: aSecretOrNil [

	^ self new setPem: (H2TLSPem file: aFileReferenceOrString) password: aSecretOrNil
]

{ #category : 'private' }
H2TLSKeyFile >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'testing' }
H2TLSKeyFile >> obstacle [
	"Why I cannot be read at all, or nil"

	^ (password ifNotNil: [ password obstacle ]) ifNil: [ pem obstacle ]
]

{ #category : 'accessing' }
H2TLSKeyFile >> origin [

	^ pem origin
]

{ #category : 'initialization' }
H2TLSKeyFile >> setPem: anH2TLSPem password: aSecretOrNil [

	pem := anH2TLSPem.
	password := aSecretOrNil
]

{ #category : 'accessing' }
H2TLSKeyFile >> stamp [

	^ {
		  pem stamp.
		  password }
]

{ #category : 'reading' }
H2TLSKeyFile >> valueWithAddress: aBlock [
	"Gives the block the address of the key, and answers what it answers. Answers 0 when there is no key, and OpenSSL knows why. Who asks holds OpenSSL."

	| address |
	address := self valueWithPassword: [ :aPassword | self crypto readKeyFrom: pem password: aPassword ].
	address isNull ifTrue: [ ^ 0 ].
	^ [ aBlock value: address ] ensure: [ self crypto freeKey: address ]
]

{ #category : 'private' }
H2TLSKeyFile >> valueWithPassword: aBlock [
	"Without a password there is an empty one, or OpenSSL would ask for it on the terminal."

	^ password ifNil: [ aBlock value: #[ 0 ] ] ifNotNil: [ password valueWithAddress: aBlock ]
]
