"
I give a test an authority of its own and a certificate for localhost, in a directory that is deleted after the test.
"
Class {
	#name : 'H2TLSTestCase',
	#superclass : 'TestCase',
	#instVars : [
		'directory',
		'authority',
		'certificate'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'testing' }
H2TLSTestCase class >> isAbstract [

	^ self == H2TLSTestCase
]

{ #category : 'helpers' }
H2TLSTestCase >> clientSettings [
	"They trust my authority only."

	^ H2ClientTLSSettings new
		  certificateAuthoritiesFile: authority file;
		  yourself
]

{ #category : 'helpers' }
H2TLSTestCase >> serverSettings [

	^ H2ServerTLSSettings new
		  certificateFile: certificate file keyFile: certificate keyFile;
		  yourself
]

{ #category : 'running' }
H2TLSTestCase >> setUp [

	super setUp.
	directory := FileLocator temp asFileReference / ('pharo-http2-' , UUID new asString).
	directory ensureCreateDirectory.
	authority := H2TestCertificate authorityIn: directory.
	certificate := authority issueFor: 'DNS:localhost,IP:127.0.0.1'
]

{ #category : 'running' }
H2TLSTestCase >> tearDown [

	directory ifNotNil: [ directory deleteAll ].
	super tearDown
]

{ #category : 'helpers' }
H2TLSTestCase >> waitUntil: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 10000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	self assert: aBlock value
]
