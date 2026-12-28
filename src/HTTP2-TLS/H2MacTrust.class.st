"
I ask macOS whether it trusts the certificate of a server, as Safari does. So what the keychain trusts or distrusts counts.

	H2MacTrust uniqueInstance refusalOf: { certificate } from: 'example.com' within: 10

I use two parts of the system: Security, which judges, and Core Foundation, which holds the arguments. Everything that I create there I release.
"
Class {
	#name : 'H2MacTrust',
	#superclass : 'H2SystemTrust',
	#category : 'HTTP2-TLS-System',
	#package : 'HTTP2-TLS',
	#tag : 'System'
}

{ #category : 'testing' }
H2MacTrust class >> isOfThisPlatform [

	^ OSPlatform current isMacOS
]

{ #category : 'private' }
H2MacTrust >> certificateFrom: bytes [
	"Null when they are no certificate"

	| data |
	data := self foundation newData: bytes size: bytes size.
	^ [ self newCertificate: data ] ensure: [ self foundation release: data ]
]

{ #category : 'private' }
H2MacTrust >> chainOf: certificates [
	"macOS finds out itself which of them it needs, and in which order. It cannot read all that a server can send, and then does without. Only the first one has to be there, and newTrustOf:policy: answers null when it is not."

	| chain |
	chain := self foundation newArray.
	certificates withIndexDo: [ :each :index |
			| certificate |
			certificate := self certificateFrom: each.
			(certificate isNull and: [ index = 1 ]) ifTrue: [ ^ chain ].
			certificate isNull ifFalse: [
					self foundation
						add: certificate to: chain;
						release: certificate ] ].
	^ chain
]

{ #category : 'private' }
H2MacTrust >> foundation [

	^ H2CoreFoundation uniqueInstance
]

{ #category : 'private' }
H2MacTrust >> judgementOf: certificates from: serverName [
	"Without a name, macOS would not look at the names."

	| chain name policy trust |
	chain := name := policy := trust := ExternalAddress null.
	^ [
		  chain := self chainOf: certificates.
		  name := self foundation newString: serverName.
		  name isNull ifFalse: [
				  policy := self newPolicyFor: name.
				  trust := self newTrustOf: chain policy: policy ].
		  trust isNull
			  ifTrue: [ 'macOS cannot read it' ]
			  ifFalse: [ self judgementOfTrust: trust ] ] ensure: [
			  {
				  trust.
				  policy.
				  name.
				  chain } do: [ :each | self foundation release: each ] ]
]

{ #category : 'private' }
H2MacTrust >> judgementOfTrust: trust [

	| errorHolder error |
	errorHolder := ExternalAddress allocate: 8.
	^ [
		  errorHolder pointerAt: 1 put: ExternalAddress null.
		  (self judgeWith: {
				   trust.
				   errorHolder }) = 1
			  ifTrue: [ nil ]
			  ifFalse: [
					  error := errorHolder pointerAt: 1.
					  error isNull
						  ifTrue: [ 'macOS gives no reason' ]
						  ifFalse: [ [ self textOfError: error ] ensure: [ self foundation release: error ] ] ] ] ensure: [ errorHolder free ]
]

{ #category : 'accessing' }
H2MacTrust >> libraryName [

	^ '/System/Library/Frameworks/Security.framework/Security'
]

{ #category : 'private' }
H2MacTrust >> newCertificate: data [

	^ self ffiCall: #( void * SecCertificateCreateWithData #( NULL , void * data ) )
]

{ #category : 'private' }
H2MacTrust >> newJudging [

	^ TFExternalFunction
		  name: 'SecTrustEvaluateWithError'
		  moduleName: self libraryName
		  parameterTypes: {
				  TFBasicType pointer.
				  TFBasicType pointer }
		  returnType: TFBasicType uint8
]

{ #category : 'private' }
H2MacTrust >> newPolicyFor: name [
	"What macOS asks of the server of this name. 1 says that it is a server."

	^ self ffiCall: #( void * SecPolicyCreateSSL #( uint8 1 , void * name ) )
]

{ #category : 'private' }
H2MacTrust >> newTrustOf: chain policy: policy [
	"Null when it cannot be made"

	| holder |
	holder := ByteArray new: 8.
	self newTrustOf: chain policy: policy into: holder.
	^ holder pointerAt: 1
]

{ #category : 'private' }
H2MacTrust >> newTrustOf: chain policy: policy into: holder [
	"Answers 0 when it succeeds."

	^ self ffiCall: #( int32 SecTrustCreateWithCertificates #( void * chain , void * policy , void * holder ) )
]

{ #category : 'private' }
H2MacTrust >> textOfError: error [
	"macOS only says 'not trusted' of an authority that it does not know."

	| text |
	text := self foundation textOfError: error.
	^ (self unknownAuthorityErrors includes: (self foundation codeOf: error))
		  ifTrue: [ 'no trusted authority has signed it, ' , text ]
		  ifFalse: [ text ]
]

{ #category : 'constants' }
H2MacTrust >> unknownAuthorityErrors [
	"errSecCreateChainFailed for an authority that macOS does not find, and errSecNotTrusted for one that signs itself"

	^ #( -25318 -67843 )
]
