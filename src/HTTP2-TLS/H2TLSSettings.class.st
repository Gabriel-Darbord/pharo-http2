"
I say which files one side of TLS uses. My subclasses are the two sides, H2ClientTLSSettings and H2ServerTLSSettings.

All files are PEM. I read them when they are first needed, and again when one of them has changed. So a certificate can be renewed while the image runs.

I never show the password of a key.

- certificateFile: the certificate of this side, then those between it and its authority;
- keyFile: its key, nil when it is in the same file;
- context: what I made of the files.
"
Class {
	#name : 'H2TLSSettings',
	#superclass : 'Object',
	#instVars : [
		'certificateFile',
		'keyFile',
		'keyPassword',
		'context'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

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
	"For a key that is encrypted."

	certificateFile := aFileReferenceOrString.
	keyFile := anotherFileReferenceOrString.
	keyPassword := aStringOrNil.
	self forgetContext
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
	"What changes when a file does."

	^ self files collect: [ :each | self stampOf: each ]
]

{ #category : 'private' }
H2TLSSettings >> files [
	"All that I read. Some can be nil."

	^ {
		  certificateFile.
		  keyFile }
]

{ #category : 'private' }
H2TLSSettings >> forgetContext [

	context := nil
]

{ #category : 'accessing' }
H2TLSSettings >> keyFile [
	"Without a file of its own, the key is looked for in the file of the certificate."

	^ keyFile ifNil: [ certificateFile ]
]

{ #category : 'accessing' }
H2TLSSettings >> keyPassword [

	^ keyPassword
]

{ #category : 'private' }
H2TLSSettings >> newContext: stamps [

	^ self subclassResponsibility
]

{ #category : 'private' }
H2TLSSettings >> stampOf: aFileReferenceOrString [

	| file |
	aFileReferenceOrString ifNil: [ ^ nil ].
	file := aFileReferenceOrString asFileReference.
	file exists ifFalse: [ ^ nil ].
	^ {
		  file fullName.
		  file size.
		  file modificationTime }
]
