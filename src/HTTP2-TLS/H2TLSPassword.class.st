"
I am the password of a key, kept in the image as it was given. So the settings still work in an image that was saved and started again.

	H2TLSPassword from: 'the password of the key'

Whoever can read the image, or the file PharoDebug.log, can read me too. An H2TLSSecret has the same messages and keeps the password out of both. It has to be given again when the image was started again.
"
Class {
	#name : 'H2TLSPassword',
	#superclass : 'Object',
	#instVars : [
		'text'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TLSPassword class >> from: aString [

	^ self new setText: aString
]

{ #category : 'testing' }
H2TLSPassword >> obstacle [
	"Why I cannot be used, or nil"

	| secret |
	secret := H2TLSSecret from: text.
	^ [ secret obstacle ] ensure: [ secret free ]
]

{ #category : 'initialization' }
H2TLSPassword >> setText: aString [

	text := aString
]

{ #category : 'reading' }
H2TLSPassword >> valueWithAddress: aBlock [
	"Gives the block the address of the text, which ends with a zero as C wants it. Who asks holds OpenSSL."

	| secret |
	secret := H2TLSSecret from: text.
	^ [ secret valueWithAddress: aBlock ] ensure: [ secret free ]
]
