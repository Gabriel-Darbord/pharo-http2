"
I test which files the settings accept, when they are read again, and that the password of a key is never shown.
"
Class {
	#name : 'H2TLSSettingsTest',
	#superclass : 'H2TLSTestCase',
	#instVars : [
		'settings'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
H2TLSSettingsTest >> assertRefusedBecause: aString [

	self
		should: [ settings context ]
		raise: H2TLSError
		whoseDescriptionIncludes: aString
		description: 'The settings are refused with a reason'
]

{ #category : 'running' }
H2TLSSettingsTest >> setUp [

	super setUp.
	settings := H2ClientTLSSettings new
]

{ #category : 'tests' }
H2TLSSettingsTest >> testAcceptsAnyServerCertificateOnlyWhenAsked [

	self assert: settings context isVerifying.
	settings acceptAnyServerCertificate.
	self deny: settings context isVerifying
]

{ #category : 'tests' }
H2TLSSettingsTest >> testDoesNotAskForAMissingPassword [
	"OpenSSL would ask on the terminal, and the image would wait for it."

	settings certificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'secret').
	self assertRefusedBecause: 'The key cannot be read from'
]

{ #category : 'tests' }
H2TLSSettingsTest >> testForgetsASecretWithTheImage [
	"Then the memory of OpenSSL is gone, and its addresses are null."

	| secret |
	secret := H2TLSSecret from: 'open sesame'.
	settings certificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'open sesame') secret: secret.
	self assert: settings context isVerifying.
	secret free.
	settings certificateAuthoritiesFile: authority file.
	self assertRefusedBecause: 'its password has to be given again'
]

{ #category : 'tests' }
H2TLSSettingsTest >> testKeepsWhatItHasRead [

	settings certificateAuthoritiesFile: authority file.
	self assert: settings context identicalTo: settings context
]

{ #category : 'tests' }
H2TLSSettingsTest >> testLogHasNoSecret [
	"Pharo writes the stack of an error that nobody handles to PharoDebug.log, with the variables of each receiver and method."

	| log |
	settings
		certificateFile: certificate file
		keyFile: (certificate keyFileWithPassword: 'the right one')
		secret: (H2TLSSecret from: 'open sesame').
	self
		should: [ settings context ]
		raise: H2TLSError
		withExceptionDo: [ :error | log := String streamContents: [ :out | error signalerContext errorReportOn: out ] ].
	self assert: (log includesSubstring: 'H2TLSSettings)>>context').
	self deny: (log includesSubstring: 'sesame')
]

{ #category : 'tests' }
H2TLSSettingsTest >> testNeverShowsThePassword [

	| text |
	settings certificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'the right one') password: 'open sesame'.
	self should: [ settings context ] raise: H2TLSError withExceptionDo: [ :error | text := error description ].
	self deny: (text includesSubstring: 'sesame').
	self deny: (settings printString includesSubstring: 'sesame')
]

{ #category : 'tests' }
H2TLSSettingsTest >> testOverwritesItsCopyOfASecret [

	| bytes secret text |
	text := 's' , (Character value: 233) asString , 'same'.
	bytes := text utf8Encoded.
	secret := H2TLSSecret new.
	secret setBytes: bytes.
	self assert: bytes equals: (ByteArray new: 7).
	self assert: secret obstacle isNil.
	self
		assert: (H2OpenSSLLibrary critical: [ secret valueWithAddress: [ :address | address copyFrom: 1 to: 8 ] ])
		equals: text utf8Encoded , #[ 0 ].
	secret free
]

{ #category : 'tests' }
H2TLSSettingsTest >> testReadsAChangedFileAgain [

	| file before |
	file := self writeText: authority file contents.
	settings certificateAuthoritiesFile: file.
	before := settings context.
	self writeText: authority file contents , (H2TestCertificate authorityIn: directory) file contents.
	self deny: settings context identicalTo: before
]

{ #category : 'tests' }
H2TLSSettingsTest >> testReadsAgainAfterTheImageHasStarted [
	"Then the memory of before is gone, and its addresses are null."

	| before |
	settings certificateAuthoritiesFile: authority file.
	before := settings context.
	before address beNull.
	self assert: settings context isVerifying.
	self deny: settings context identicalTo: before
]

{ #category : 'tests' }
H2TLSSettingsTest >> testReadsAnEncryptedKey [

	settings certificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'secret') password: 'secret'.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
H2TLSSettingsTest >> testReadsTheKeyFromTheFileOfTheCertificate [

	settings certificateFile: (self writeText: certificate file contents , certificate keyFile contents) keyFile: nil.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
H2TLSSettingsTest >> testServerKeepsItsCertificateWhileItIsRenewed [
	"Between the two files of a new certificate, they do not belong together."

	| new certificateFile keyFile before |
	certificateFile := directory / 'server.pem'.
	keyFile := directory / 'server.key'.
	certificate file copyTo: certificateFile.
	certificate keyFile copyTo: keyFile.
	settings := H2ServerTLSSettings new
		            certificateFile: certificateFile keyFile: keyFile;
		            yourself.
	before := settings context.
	new := authority issueFor: 'DNS:localhost,DNS:a.longer.name.changes.the.size.of.the.file'.
	certificateFile delete.
	self assert: settings context identicalTo: before.
	new file copyTo: certificateFile.
	self assert: settings context identicalTo: before.
	keyFile delete.
	new keyFile copyTo: keyFile.
	self deny: settings context identicalTo: before
]

{ #category : 'tests' }
H2TLSSettingsTest >> testServerNeedsACertificate [

	settings := H2ServerTLSSettings new.
	self assertRefusedBecause: 'A server needs a certificate'
]

{ #category : 'tests' }
H2TLSSettingsTest >> testTakesAPasswordOutsideASCII [

	| password |
	password := 'p' , (Character value: 228) asString , 'ssword'.
	settings certificateFile: certificate file keyFile: (certificate keyFileWithPassword: password) password: password.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
H2TLSSettingsTest >> testTellsThatAFileHasNoCertificate [

	settings certificateAuthoritiesFile: (self writeText: 'This is no certificate').
	self assertRefusedBecause: 'The certificate authorities cannot be read from'
]

{ #category : 'tests' }
H2TLSSettingsTest >> testTellsThatAFileIsMissing [

	settings certificateAuthoritiesFile: directory / 'none.pem'.
	self assertRefusedBecause: 'none.pem: the file does not exist'
]

{ #category : 'tests' }
H2TLSSettingsTest >> testTellsThatTheKeyIsOfAnotherCertificate [

	settings certificateFile: certificate file keyFile: (authority issueFor: 'DNS:two') keyFile.
	self assertRefusedBecause: 'does not belong to the certificate'
]

{ #category : 'helpers' }
H2TLSSettingsTest >> writeText: aString [
	"Answers a file with it."

	| file |
	file := directory / 'text.pem'.
	file ensureDelete.
	file writeStreamDo: [ :stream | stream nextPutAll: aString ].
	^ file
]
