"
I am a PEM file, which can be replaced by a new one at any time.

	(H2TLSPem file: 'server.pem') stamp
"
Class {
	#name : 'H2TLSPemFile',
	#superclass : 'H2TLSPem',
	#instVars : [
		'file'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'reading' }
H2TLSPemFile >> newBIO [

	^ self crypto newFile: file fullName utf8Encoded , #[ 0 ] mode: 'rb' asByteArray , #[ 0 ]
]

{ #category : 'testing' }
H2TLSPemFile >> obstacle [
	"OpenSSL 3 gives no text when a file is missing."

	^ file exists ifFalse: [ 'the file does not exist' ]
]

{ #category : 'accessing' }
H2TLSPemFile >> origin [

	^ file fullName
]

{ #category : 'initialization' }
H2TLSPemFile >> setFile: aFileReference [

	file := aFileReference
]

{ #category : 'accessing' }
H2TLSPemFile >> stamp [

	^ file exists ifTrue: [
			  {
				  file fullName.
				  file size.
				  file modificationTime.
				  file inode } ]
]
