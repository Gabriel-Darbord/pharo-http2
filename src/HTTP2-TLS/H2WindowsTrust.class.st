"
I ask Windows whether it trusts the certificate of a server, as Edge does. So its certificate store counts, with what an administrator trusts or distrusts. Windows also fetches an authority from Microsoft when it first needs it.

	H2WindowsTrust uniqueInstance refusalOf: { certificate } from: 'example.com' within: 10

Windows looks whether a certificate was revoked. When it cannot find out, for example because the list is not reachable, I trust the certificate, as the browsers do.

The structures of Windows are written by hand here. The numbers are the offsets of their fields in bytes, on a system of 64 bits.
"
Class {
	#name : 'H2WindowsTrust',
	#superclass : 'H2SystemTrust',
	#category : 'HTTP2-TLS-System',
	#package : 'HTTP2-TLS',
	#tag : 'System'
}

{ #category : 'testing' }
H2WindowsTrust class >> isOfThisPlatform [

	^ OSPlatform current isWindows
]

{ #category : 'constants' }
H2WindowsTrust class >> reasons [
	"The errors that a check can give, by their names in winerror.h: CERT_E_EXPIRED, CERT_E_VALIDITYPERIODNESTING, CERT_E_ROLE, CERT_E_CRITICAL, CERT_E_UNTRUSTEDROOT, CERT_E_CHAINING, CERT_E_REVOKED, CERT_E_CN_NO_MATCH, CERT_E_WRONG_USAGE, TRUST_E_EXPLICIT_DISTRUST, CERT_E_UNTRUSTEDCA, CERT_E_INVALID_NAME, TRUST_E_CERT_SIGNATURE, TRUST_E_BASIC_CONSTRAINTS and CRYPT_E_REVOKED"

	^ {
		  (16r800B0101 -> 'it has expired or is not yet valid').
		  (16r800B0102 -> 'it is valid at another time than its authority').
		  (16r800B0103 -> 'a certificate of its chain may not sign others').
		  (16r800B0105 -> 'it has a critical extension that Windows does not know').
		  (16r800B0109 -> 'no trusted authority has signed it').
		  (16r800B010A -> 'no trusted authority was found that has signed it').
		  (16r800B010C -> 'it was revoked').
		  (16r800B010F -> 'it is for another name').
		  (16r800B0110 -> 'it is not made for a server').
		  (16r800B0111 -> 'it is distrusted on this computer').
		  (16r800B0112 -> 'its authority is not trusted for servers').
		  (16r800B0114 -> 'its authority may not sign this name').
		  (16r80096004 -> 'a signature in its chain is wrong').
		  (16r80096019 -> 'a certificate of its chain may not sign others').
		  (16r80092010 -> 'it was revoked') } asDictionary
]

{ #category : 'private' }
H2WindowsTrust >> addAll: certificates to: store [
	"Answers the first one, or null when Windows cannot read it. Windows can do without the others."

	| holder |
	holder := ByteArray new: 8.
	certificates withIndexDo: [ :each :index |
			self
				addCertificate: each
				size: each size
				to: store
				into: (index = 1
						 ifTrue: [ holder ]
						 ifFalse: [ ExternalAddress null ]) ].
	^ holder pointerAt: 1
]

{ #category : 'private' }
H2WindowsTrust >> addCertificate: bytes size: size to: store into: holder [
	"X509_ASN_ENCODING, and CERT_STORE_ADD_ALWAYS"

	^ self ffiCall: #( int32 CertAddEncodedCertificateToStore #( void * store , uint32 1 , void * bytes , uint32 size , uint32 4 , void * holder ) )
]

{ #category : 'private' }
H2WindowsTrust >> chainOf: certificate with: store [
	"Answers null when Windows cannot even try. Here Windows can use the network.
	The memory has a CERT_CHAIN_PARA in 32 bytes, the list of the one usage that it points to, the place for the answer, and the text of the usage."

	| memory usage |
	usage := self serverUsage asByteArray , #[ 0 ].
	memory := ExternalAddress allocate: 48 + usage size.
	^ [
		  memory
			  replaceFrom: 1
			  to: 48
			  with: (ByteArray new: 48)
			  startingAt: 1;
			  replaceFrom: 49
			  to: 48 + usage size
			  with: usage
			  startingAt: 1;
			  unsignedLongAt: 1 put: 32;
			  unsignedLongAt: 17 put: 1;
			  pointerAt: 25 put: memory + 32;
			  pointerAt: 33 put: memory + 48.
		  self judgeWith: {
				  ExternalAddress null.
				  certificate.
				  ExternalAddress null.
				  store.
				  memory.
				  self checkRevocation.
				  ExternalAddress null.
				  (memory + 40) }.
		  memory pointerAt: 41 ] ensure: [ memory free ]
]

{ #category : 'constants' }
H2WindowsTrust >> checkRevocation [
	"CERT_CHAIN_REVOCATION_CHECK_CHAIN_EXCLUDE_ROOT"

	^ 16r40000000
]

{ #category : 'private' }
H2WindowsTrust >> closeStore: store [

	^ self ffiCall: #( int32 CertCloseStore #( void * store , uint32 0 ) )
]

{ #category : 'private' }
H2WindowsTrust >> freeCertificate: certificate [

	^ self ffiCall: #( int32 CertFreeCertificateContext #( void * certificate ) )
]

{ #category : 'private' }
H2WindowsTrust >> freeChain: chain [

	^ self ffiCall: #( void CertFreeCertificateChain #( void * chain ) )
]

{ #category : 'constants' }
H2WindowsTrust >> ignoreName [
	"SECURITY_FLAG_IGNORE_CERT_CN_INVALID"

	^ 16r1000
]

{ #category : 'constants' }
H2WindowsTrust >> ignoreUnknownRevocation [
	"CERT_CHAIN_POLICY_IGNORE_ALL_REV_UNKNOWN_FLAGS"

	^ 16rF00
]

{ #category : 'private' }
H2WindowsTrust >> judgementOf: certificates from: serverName [

	| store certificate chain |
	certificate := chain := ExternalAddress null.
	store := self newStore.
	store isNull ifTrue: [ ^ 'Windows has no memory left' ].
	^ [
		  certificate := self addAll: certificates to: store.
		  certificate isNull
			  ifTrue: [ 'Windows cannot read it' ]
			  ifFalse: [
					  chain := self chainOf: certificate with: store.
					  chain isNull
						  ifTrue: [ 'Windows cannot check it' ]
						  ifFalse: [ self judgementOfChain: chain from: serverName ] ] ] ensure: [
			  chain isNull ifFalse: [ self freeChain: chain ].
			  certificate isNull ifFalse: [ self freeCertificate: certificate ].
			  self closeStore: store ]
]

{ #category : 'private' }
H2WindowsTrust >> judgementOfChain: chain from: serverName [
	"The memory has a CERT_CHAIN_POLICY_PARA in 16 bytes, an SSL_EXTRA_CERT_CHAIN_POLICY_PARA in 24 and a CERT_CHAIN_POLICY_STATUS in 24, then the name in UTF-16. 2 says that the certificate is of a server. Windows does not compare addresses."

	| memory name |
	name := (serverName encodeWith: 'utf-16le') , #[ 0 0 ].
	memory := ExternalAddress allocate: 64 + name size.
	^ [
		  memory
			  replaceFrom: 1
			  to: 64
			  with: (ByteArray new: 64)
			  startingAt: 1;
			  replaceFrom: 65
			  to: 64 + name size
			  with: name
			  startingAt: 1;
			  unsignedLongAt: 1 put: 16;
			  unsignedLongAt: 5 put: self ignoreUnknownRevocation;
			  pointerAt: 9 put: memory + 16;
			  unsignedLongAt: 17 put: 24;
			  unsignedLongAt: 21 put: 2;
			  pointerAt: 33 put: memory + 64;
			  unsignedLongAt: 41 put: 24.
		  (H2ClientTLSSession isAddress: serverName) ifTrue: [ memory unsignedLongAt: 25 put: self ignoreName ].
		  (self
			   verifyPolicy: self policyOfServers
			   chain: chain
			   parameters: memory
			   status: memory + 40) = 0
			  ifTrue: [ 'Windows cannot check it' ]
			  ifFalse: [ self textOfError: (memory unsignedLongAt: 45) ] ] ensure: [ memory free ]
]

{ #category : 'accessing' }
H2WindowsTrust >> libraryName [

	^ 'crypt32.dll'
]

{ #category : 'private' }
H2WindowsTrust >> newJudging [
	"The engine, the certificate, the time, the store with the others, what is asked, the flags, nothing, and where the chain goes"

	^ TFExternalFunction
		  name: 'CertGetCertificateChain'
		  moduleName: self libraryName
		  parameterTypes: {
				  TFBasicType pointer.
				  TFBasicType pointer.
				  TFBasicType pointer.
				  TFBasicType pointer.
				  TFBasicType pointer.
				  TFBasicType uint32.
				  TFBasicType pointer.
				  TFBasicType pointer }
		  returnType: TFBasicType sint32
]

{ #category : 'private' }
H2WindowsTrust >> newStore [
	"In memory only: CERT_STORE_PROV_MEMORY"

	^ self openStore: (ExternalAddress fromAddress: 2)
]

{ #category : 'private' }
H2WindowsTrust >> openStore: provider [

	^ self ffiCall: #( void * CertOpenStore #( void * provider , uint32 0 , size_t 0 , uint32 0 , NULL ) )
]

{ #category : 'constants' }
H2WindowsTrust >> policyOfServers [
	"CERT_CHAIN_POLICY_SSL, a small number in the place of a name"

	^ ExternalAddress fromAddress: 4
]

{ #category : 'constants' }
H2WindowsTrust >> serverUsage [
	"The purpose that the certificate must have: szOID_PKIX_KP_SERVER_AUTH"

	^ '1.3.6.1.5.5.7.3.1'
]

{ #category : 'private' }
H2WindowsTrust >> textOfError: error [
	"Answers nil when there is none."

	error = 0 ifTrue: [ ^ nil ].
	^ self class reasons at: error ifAbsent: [ 'error 0x{1} of Windows' format: { error printStringHex } ]
]

{ #category : 'private' }
H2WindowsTrust >> verifyPolicy: policy chain: chain parameters: parameters status: status [
	"Answers 0 when Windows does not know the policy."

	^ self ffiCall: #( int32 CertVerifyCertificateChainPolicy #( void * policy , void * chain , void * parameters , void * status ) )
]
