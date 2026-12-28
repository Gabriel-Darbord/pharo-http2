"
I add what a test needs to make keys and certificates. See H2TestCertificate, which is easier to use.

	key := H2TestLibCrypto uniqueInstance newKey
"
Class {
	#name : 'H2TestLibCrypto',
	#superclass : 'H2LibCrypto',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'certificates' }
H2TestLibCrypto >> addCommonName: bytes size: size to: name [
	"0x1000 is MBSTRING_UTF8."

	^ self
		  addField: 'CN'
		  type: 16r1000
		  bytes: bytes
		  size: size
		  to: name
]

{ #category : 'certificates' }
H2TestLibCrypto >> addExtension: extension to: certificate [

	^ self ffiCall: #( int X509_add_ext #( void * certificate , void * extension , int -1 ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> addField: field type: type bytes: bytes size: size to: name [

	^ self ffiCall: #( int X509_NAME_add_entry_by_txt #( void * name , String field , int type , void * bytes , int size , int -1 , int 0 ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> controlKeyContext: context type: type operations: operations command: command number: number [

	^ self ffiCall: #( int EVP_PKEY_CTX_ctrl #( void * context , int type , int operations , int command , int number , NULL ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> endOf: certificate [

	^ self ffiCall: #( void * X509_getm_notAfter #( void * certificate ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> freeExtension: extension [

	^ self ffiCall: #( void X509_EXTENSION_free #( void * extension ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> freeKeyContext: context [

	^ self ffiCall: #( void EVP_PKEY_CTX_free #( void * context ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> generateKey: context into: holder [

	^ self ffiCall: #( int EVP_PKEY_keygen #( void * context , void * holder ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> keyCipher [

	^ self ffiCall: #( void * EVP_aes_256_cbc #( ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> newCertificate [

	^ self ffiCall: #( void * X509_new #( ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> newExtension: type value: value [

	^ self ffiCall: #( void * X509V3_EXT_conf_nid #( NULL , NULL , int type , String value ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> newKey [
	"On the curve P-256, as most servers have it. macOS takes no Ed25519 from a server. 408 is EVP_PKEY_EC."

	| context holder |
	context := self newKeyContext: 408 engine: ExternalAddress null.
	self
		startKeyGeneration: context;
		useCurve: 415 with: context.
	holder := ByteArray new: 8.
	self generateKey: context into: holder.
	self freeKeyContext: context.
	^ holder pointerAt: 1
]

{ #category : 'keys' }
H2TestLibCrypto >> newKeyContext: type engine: engine [

	^ self ffiCall: #( void * EVP_PKEY_CTX_new_id #( int type , void * engine ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> serialNumberOf: certificate [

	^ self ffiCall: #( void * X509_get_serialNumber #( void * certificate ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> setIssuer: name certificate: certificate [

	^ self ffiCall: #( int X509_set_issuer_name #( void * certificate , void * name ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> setKey: key certificate: certificate [

	^ self ffiCall: #( int X509_set_pubkey #( void * certificate , void * key ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> setNumber: number to: value [

	^ self ffiCall: #( int ASN1_INTEGER_set #( void * number , long value ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> setTime: time secondsFromNow: seconds [

	^ self ffiCall: #( void * X509_gmtime_adj #( void * time , long seconds ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> setVersion: version certificate: certificate [

	^ self ffiCall: #( int X509_set_version #( void * certificate , long version ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> sign: certificate with: key [

	^ self sign: certificate with: key digest: self sha256
]

{ #category : 'certificates' }
H2TestLibCrypto >> sign: certificate with: key digest: digest [

	^ self ffiCall: #( int X509_sign #( void * certificate , void * key , void * digest ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> startKeyGeneration: context [

	^ self ffiCall: #( int EVP_PKEY_keygen_init #( void * context ) )
]

{ #category : 'certificates' }
H2TestLibCrypto >> startOf: certificate [

	^ self ffiCall: #( void * X509_getm_notBefore #( void * certificate ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> useCurve: curve with: context [
	"0x1001 is EVP_PKEY_CTRL_EC_PARAMGEN_CURVE_NID. The operations are EVP_PKEY_OP_PARAMGEN and EVP_PKEY_OP_KEYGEN."

	^ self
		  controlKeyContext: context
		  type: 408
		  operations: 2 + 4
		  command: 16r1001
		  number: curve
]

{ #category : 'certificates' }
H2TestLibCrypto >> writeCertificate: certificate to: bio [

	^ self ffiCall: #( int PEM_write_bio_X509 #( void * bio , void * certificate ) )
]

{ #category : 'keys' }
H2TestLibCrypto >> writeKey: key to: bio cipher: cipher password: password size: size [

	^ self ffiCall:
		  #( int PEM_write_bio_PrivateKey #( void * bio , void * key , void * cipher , void * password , int size , NULL , NULL ) )
]
