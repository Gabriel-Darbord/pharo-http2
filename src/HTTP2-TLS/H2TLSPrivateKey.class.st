"
I am the key of a certificate, given from memory. OpenSSL reads it at once and keeps it. I only know its address, so no inspector and no saved image shows the key.

	H2TLSPrivateKey fromPem: aStringOrByteArray password: nil

I signal no error when this is no key, or when the password is wrong. obstacle says so, and the context that needs me signals it. The key and the password are then no longer on the stack, which Pharo writes to PharoDebug.log. An image that was saved and started again has lost me, and obstacle says that too.

H2TLSKeyFile has the same messages, for a key in a file.
"
Class {
	#name : 'H2TLSPrivateKey',
	#superclass : 'Object',
	#instVars : [
		'handle'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSPrivateKey class >> fromPem: aStringOrByteArray password: aStringOrNil [

	^ self new setPem: aStringOrByteArray password: (H2TLSSecret from: (aStringOrNil ifNil: [ '' ]))
]

{ #category : 'private' }
H2TLSPrivateKey >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'testing' }
H2TLSPrivateKey >> obstacle [
	"Why I cannot be used, or nil"

	handle ifNil: [ ^ 'this is no key in PEM, or its password is wrong' ].
	^ handle isFree ifTrue: [ 'the image was started again, and the key has to be given again' ]
]

{ #category : 'private' }
H2TLSPrivateKey >> open: aByteArray password: anH2TLSSecret [

	| address bio |
	self crypto clearErrors.
	bio := self crypto newMemoryWith: aByteArray.
	bio isNull ifTrue: [ ^ self ].
	address := [ anH2TLSSecret valueWithAddress: [ :password | self crypto readKeyOf: bio password: password ] ] ensure: [
		           self crypto freeBIO: bio ].
	self crypto clearErrors.
	address isNull ifTrue: [ ^ self ].
	handle := H2OpenSSLHandle
		          on: address
		          library: self crypto
		          freeSelector: #freeKey:
		          owner: self
]

{ #category : 'accessing' }
H2TLSPrivateKey >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
H2TLSPrivateKey >> setPem: aStringOrByteArray password: anH2TLSSecret [
	"Signals nothing, see the comment of the class. The memory of an object that is gone is not empty, and a saved image can still have it. So I overwrite a copy that I made."

	| bytes |
	[
		bytes := aStringOrByteArray asByteArray.
		anH2TLSSecret obstacle ifNil: [ H2OpenSSLLibrary critical: [ self open: bytes password: anH2TLSSecret ] ].
		bytes == aStringOrByteArray ifFalse: [ bytes atAllPut: 0 ] ]
		on: Error
		do: [ :error | error return ].
	anH2TLSSecret free
]

{ #category : 'accessing' }
H2TLSPrivateKey >> stamp [

	^ self
]

{ #category : 'reading' }
H2TLSPrivateKey >> valueWithAddress: aBlock [
	"Gives the block the address of the key, and answers what it answers. Who asks holds OpenSSL, and has asked for an obstacle first."

	^ aBlock value: handle address
]
