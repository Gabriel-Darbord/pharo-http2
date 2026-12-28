"
I am the functions of libcrypto that my package needs: buffers in memory, the reading of certificates and keys, what a certificate has to fulfil, and the text of an error.

	H2LibCrypto uniqueInstance verifyErrorText: 10. ""'certificate has expired'""

Each of my methods is one function of C, unless its comment says more. My callers hold OpenSSL with critical:. My names are those that OpenSSL 1.1 and 3 both have.
"
Class {
	#name : 'H2LibCrypto',
	#superclass : 'H2OpenSSLLibrary',
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'verifying' }
H2LibCrypto >> addCertificate: certificate toStore: store [

	^ self ffiCall: #( int X509_STORE_add_cert #( void * store , void * certificate ) )
]

{ #category : 'private' }
H2LibCrypto >> baseName [

	^ 'libcrypto'
]

{ #category : 'input and output' }
H2LibCrypto >> bytesWrittenBy: aBlock [
	"The block writes on the BIO that it is given. Answers no bytes when OpenSSL has no memory left."

	| bio bytes |
	bio := self newMemory.
	bio isNull ifTrue: [ ^ #[  ] ].
	^ [
		  aBlock value: bio.
		  bytes := ByteArray new: (self pendingCountOf: bio).
		  bytes ifNotEmpty: [ self read: bio into: bytes count: bytes size ].
		  bytes ] ensure: [ self freeBIO: bio ]
]

{ #category : 'verifying' }
H2LibCrypto >> certificateFrom: pointerHolder size: size [
	"DER"

	^ self ffiCall: #( void * d2i_X509 #( NULL , void * pointerHolder , long size ) )
]

{ #category : 'reading PEM' }
H2LibCrypto >> certificatesFrom: anH2TLSPem do: aBlock [
	"The block gets the address of each certificate, and answers 1 when it could use it. I do the same when there is at least one, and all could be read and used. Otherwise the reason is in the list of errors."

	| bio count certificate |
	bio := anH2TLSPem newBIO.
	bio isNull ifTrue: [ ^ 0 ].
	count := 0.
	[
		[ (certificate := self readCertificateFrom: bio) isNull ] whileFalse: [
				| isUsed |
				isUsed := [ aBlock value: certificate ] ensure: [ self freeCertificate: certificate ].
				isUsed = 1 ifFalse: [ ^ 0 ].
				count := count + 1 ] ] ensure: [ self freeBIO: bio ].
	(count > 0 and: [ self hasReachedEndOfPem ]) ifFalse: [ ^ 0 ].
	self clearErrors.
	^ 1
]

{ #category : 'verifying' }
H2LibCrypto >> checkAddress: address flags: flags certificate: certificate [
	"Answers 1 when the certificate has the address, which is a text that ends with a zero."

	^ self ffiCall: #( int X509_check_ip_asc #( void * certificate , void * address , uint flags ) )
]

{ #category : 'verifying' }
H2LibCrypto >> checkHost: host size: size flags: flags certificate: certificate [
	"Answers 1 when the certificate has the name."

	^ self ffiCall: #( int X509_check_host #( void * certificate , void * host , size_t size , uint flags , NULL ) )
]

{ #category : 'errors' }
H2LibCrypto >> clearErrors [

	^ self ffiCall: #( void ERR_clear_error #( ) )
]

{ #category : 'input and output' }
H2LibCrypto >> controlBIO: bio command: command number: number pointer: pointer [

	^ self ffiCall: #( long BIO_ctrl #( void * bio , int command , long number , void * pointer ) )
]

{ #category : 'input and output' }
H2LibCrypto >> dataOf: bio [
	"The address of what is in a memory, which stays in it. 3 is BIO_CTRL_INFO."

	| holder |
	holder := ByteArray new: 8.
	self
		controlBIO: bio
		command: 3
		number: 0
		pointer: holder.
	^ holder pointerAt: 1
]

{ #category : 'certificates' }
H2LibCrypto >> dataOfString: string [

	^ self ffiCall: #( void * ASN1_STRING_get0_data #( void * string ) )
]

{ #category : 'certificates' }
H2LibCrypto >> derOf: certificate [

	^ self bytesWrittenBy: [ :bio | self writeDerOf: certificate to: bio ]
]

{ #category : 'certificates' }
H2LibCrypto >> digestOf: certificate method: method into: buffer [
	"The buffer has room for the whole digest."

	^ self ffiCall: #( int X509_digest #( void * certificate , void * method , void * buffer , NULL ) )
]

{ #category : 'certificates' }
H2LibCrypto >> extension: type of: certificate [
	"The decoded value, or null when there is none, or not exactly one"

	^ self ffiCall: #( void * X509_get_ext_d2i #( void * certificate , int type , NULL , NULL ) )
]

{ #category : 'errors' }
H2LibCrypto >> firstError [
	"The oldest error is the cause of the others. Empties the list. 0 when there is none."

	| error |
	error := self nextError.
	self clearErrors.
	^ error
]

{ #category : 'errors' }
H2LibCrypto >> firstErrorText [

	^ self textOfError: self firstError
]

{ #category : 'input and output' }
H2LibCrypto >> freeBIO: bio [

	^ self ffiCall: #( int BIO_free #( void * bio ) )
]

{ #category : 'verifying' }
H2LibCrypto >> freeCertificate: certificate [

	^ self ffiCall: #( void X509_free #( void * certificate ) )
]

{ #category : 'reading PEM' }
H2LibCrypto >> freeKey: key [

	^ self ffiCall: #( void EVP_PKEY_free #( void * key ) )
]

{ #category : 'certificates' }
H2LibCrypto >> freeNames: names [

	^ self ffiCall: #( void GENERAL_NAMES_free #( void * names ) )
]

{ #category : 'reading PEM' }
H2LibCrypto >> hasReachedEndOfPem [
	"Whether the last reading failed only because nothing more came. The reason is in the last bits, and 108 is PEM_R_NO_START_LINE."

	^ (self lastError bitAnd: 16rFFF) = 108
]

{ #category : 'errors' }
H2LibCrypto >> isNoCommonProtocolError: error [
	"Whether this side refuses all protocols that the other one offers: SSL_R_NO_APPLICATION_PROTOCOL."

	^ (error bitAnd: 16rFFF) = 235
]

{ #category : 'errors' }
H2LibCrypto >> isNoProtocolError: error [
	"Whether the other side has ended the handshake with the alert no_application_protocol. The reason is in the last bits, and an alert of the other side counts from 1000."

	^ (error bitAnd: 16rFFF) = 1120
]

{ #category : 'errors' }
H2LibCrypto >> lastError [
	"The newest, which stays in the list"

	^ self ffiCall: #( ulong ERR_peek_last_error #( ) )
]

{ #category : 'input and output' }
H2LibCrypto >> memoryMethod [

	^ self ffiCall: #( void * BIO_s_mem #( ) )
]

{ #category : 'input and output' }
H2LibCrypto >> newBIO: method [

	^ self ffiCall: #( void * BIO_new #( void * method ) )
]

{ #category : 'input and output' }
H2LibCrypto >> newFile: path mode: mode [
	"Null when the file cannot be opened"

	^ self ffiCall: #( void * BIO_new_file #( void * path , void * mode ) )
]

{ #category : 'input and output' }
H2LibCrypto >> newMemory [

	^ self newBIO: self memoryMethod
]

{ #category : 'input and output' }
H2LibCrypto >> newMemoryWith: aByteArray [
	"Holds a copy of the bytes. BIO_free overwrites it."

	| bio |
	bio := self newMemory.
	bio isNull ifFalse: [ self write: bio from: aByteArray count: aByteArray size ].
	^ bio
]

{ #category : 'errors' }
H2LibCrypto >> nextError [
	"The oldest. 0 when there is none"

	^ self ffiCall: #( ulong ERR_get_error #( ) )
]

{ #category : 'input and output' }
H2LibCrypto >> pendingCountOf: bio [

	^ self ffiCall: #( size_t BIO_ctrl_pending #( void * bio ) )
]

{ #category : 'input and output' }
H2LibCrypto >> read: bio into: buffer count: count [

	^ self ffiCall: #( int BIO_read #( void * bio , void * buffer , int count ) )
]

{ #category : 'reading PEM' }
H2LibCrypto >> readCertificateFrom: bio [
	"Null at the end, and when it is damaged"

	^ self ffiCall: #( void * PEM_read_bio_X509 #( void * bio , NULL , NULL , NULL ) )
]

{ #category : 'reading PEM' }
H2LibCrypto >> readKeyFrom: anH2TLSPem password: password [
	"Null when there is none. The password ends with a zero."

	| bio |
	bio := anH2TLSPem newBIO.
	bio isNull ifTrue: [ ^ bio ].
	^ [ self readKeyOf: bio password: password ] ensure: [ self freeBIO: bio ]
]

{ #category : 'reading PEM' }
H2LibCrypto >> readKeyOf: bio password: password [
	"Without a callback, OpenSSL takes the last argument for the password. When it is null too, it would ask on the terminal."

	^ self ffiCall: #( void * PEM_read_bio_PrivateKey #( void * bio , NULL , NULL , void * password ) )
]

{ #category : 'errors' }
H2LibCrypto >> reasonOfError: error [
	"Can be null."

	^ self ffiCall: #( void * ERR_reason_error_string #( ulong error ) )
]

{ #category : 'verifying' }
H2LibCrypto >> setAddress: address verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set1_ip_asc #( void * parameters , void * address ) )
]

{ #category : 'verifying' }
H2LibCrypto >> setFlags: flags verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set_flags #( void * parameters , ulong flags ) )
]

{ #category : 'verifying' }
H2LibCrypto >> setHost: host size: size verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set1_host #( void * parameters , void * host , size_t size ) )
]

{ #category : 'verifying' }
H2LibCrypto >> setHostFlags: flags verifyParameters: parameters [

	^ self ffiCall: #( void X509_VERIFY_PARAM_set_hostflags #( void * parameters , uint flags ) )
]

{ #category : 'certificates' }
H2LibCrypto >> sha256 [

	^ self ffiCall: #( void * EVP_sha256 #( ) )
]

{ #category : 'certificates' }
H2LibCrypto >> sizeOfStack: stack [

	^ self ffiCall: #( int OPENSSL_sk_num #( void * stack ) )
]

{ #category : 'certificates' }
H2LibCrypto >> sizeOfString: string [

	^ self ffiCall: #( int ASN1_STRING_length #( void * string ) )
]

{ #category : 'certificates' }
H2LibCrypto >> stack: stack at: index [
	"The first index is 0."

	^ self ffiCall: #( void * OPENSSL_sk_value #( void * stack , int index ) )
]

{ #category : 'certificates' }
H2LibCrypto >> subjectOf: certificate [

	^ self ffiCall: #( void * X509_get_subject_name #( void * certificate ) )
]

{ #category : 'errors' }
H2LibCrypto >> textOfError: error [

	| reason |
	error = 0 ifTrue: [ ^ 'OpenSSL gives no reason' ].
	reason := self reasonOfError: error.
	^ reason isNull
		  ifTrue: [ self textOfUnnamedError: error ]
		  ifFalse: [ reason bytesFromCString utf8Decoded ]
]

{ #category : 'errors' }
H2LibCrypto >> textOfUnnamedError: error [
	"OpenSSL 1.1 has no text for the alert no_application_protocol."

	^ (self isNoProtocolError: error)
		  ifTrue: [ 'tlsv1 alert no application protocol' ]
		  ifFalse: [ 'error 0x{1} of OpenSSL' format: { error printStringHex } ]
]

{ #category : 'verifying' }
H2LibCrypto >> trustEachGivenCertificate: parameters [
	"X509_V_FLAG_PARTIAL_CHAIN. A certificate that the user trusts is trusted, also when it is not an authority. Go does the same."

	^ self setFlags: 16r80000 verifyParameters: parameters
]

{ #category : 'certificates' }
H2LibCrypto >> valueOfName: name typeInto: typeHolder [

	^ self ffiCall: #( void * GENERAL_NAME_get0_value #( void * name , void * typeHolder ) )
]

{ #category : 'verifying' }
H2LibCrypto >> verifyErrorString: code [

	^ self ffiCall: #( void * X509_verify_cert_error_string #( long code ) )
]

{ #category : 'verifying' }
H2LibCrypto >> verifyErrorText: code [

	^ (self verifyErrorString: code) bytesFromCString utf8Decoded
]

{ #category : 'accessing' }
H2LibCrypto >> versionNumber [
	"0x30000000 for 3.0.0, 0x1010100F for 1.1.1"

	^ self ffiCall: #( ulong OpenSSL_version_num #( ) )
]

{ #category : 'input and output' }
H2LibCrypto >> write: bio from: buffer count: count [

	^ self ffiCall: #( int BIO_write #( void * bio , void * buffer , int count ) )
]

{ #category : 'certificates' }
H2LibCrypto >> writeDerOf: certificate to: bio [

	^ self ffiCall: #( int i2d_X509_bio #( void * bio , void * certificate ) )
]

{ #category : 'certificates' }
H2LibCrypto >> writeName: name to: bio flags: flags [

	^ self ffiCall: #( int X509_NAME_print_ex #( void * bio , void * name , int 0 , ulong flags ) )
]
