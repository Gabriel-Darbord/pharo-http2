"
I hold a password in the memory of OpenSSL and not in the image. An inspector, an error or a saved image shows no more of it than an address, and OpenSSL overwrites it when I am freed.

	secret := H2TLSSecret from: 'the password of the key'.
	secret obstacle. ""nil, or why it cannot be used: after the image was saved and started again, it has to be given again""
	secret valueWithAddress: [ :address | ""a function of OpenSSL reads it here"" ]

I signal no error when I am made. The password would be on the stack, which Pharo writes to PharoDebug.log.
"
Class {
	#name : 'H2TLSSecret',
	#superclass : 'Object',
	#instVars : [
		'handle'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSSecret class >> from: aString [

	^ self new setText: aString
]

{ #category : 'private' }
H2TLSSecret >> crypto [

	^ H2LibCrypto uniqueInstance
]

{ #category : 'freeing' }
H2TLSSecret >> free [

	handle ifNotNil: [ handle free ]
]

{ #category : 'testing' }
H2TLSSecret >> obstacle [
	"Why I cannot be used, or nil"

	handle ifNil: [ ^ 'its password is not a text' ].
	^ handle isFree ifTrue: [ 'the image was started again, and its password has to be given again' ]
]

{ #category : 'initialization' }
H2TLSSecret >> setBytes: aByteArray [
	"Overwrites them, for the memory of an object that is gone is not empty. C wants a zero at the end."

	H2OpenSSLLibrary critical: [
			handle := H2OpenSSLHandle
				          on: (self crypto newMemoryWith: aByteArray)
				          library: self crypto
				          freeSelector: #freeBIO:
				          owner: self.
			self crypto write: handle address from: #[ 0 ] count: 1 ].
	aByteArray atAllPut: 0
]

{ #category : 'initialization' }
H2TLSSecret >> setText: aString [
	"Signals nothing, see the comment of the class. Without OpenSSL, the context that needs me says so."

	[
		H2OpenSSLLibrary version.
		self setBytes: aString utf8Encoded ]
		on: Error
		do: [ :error | error return ]
]

{ #category : 'reading' }
H2TLSSecret >> valueWithAddress: aBlock [
	"Gives the block the address of the text, which ends with a zero as C wants it. Who asks holds OpenSSL."

	^ aBlock value: (self crypto dataOf: handle address)
]
