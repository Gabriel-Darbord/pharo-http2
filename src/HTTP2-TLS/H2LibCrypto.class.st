"
I am the functions of libcrypto that the TLS stream needs: buffers in memory, what a certificate has to fulfil, and the text of an error.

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

{ #category : 'verifying' }
H2LibCrypto >> certificateFrom: pointerHolder size: size [
	"DER"

	^ self ffiCall: #( void * d2i_X509 #( NULL , void * pointerHolder , long size ) )
]

{ #category : 'errors' }
H2LibCrypto >> clearErrors [

	^ self ffiCall: #( void ERR_clear_error #( ) )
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

{ #category : 'verifying' }
H2LibCrypto >> freeCertificate: certificate [

	^ self ffiCall: #( void X509_free #( void * certificate ) )
]

{ #category : 'errors' }
H2LibCrypto >> isNoProtocolError: error [
	"Whether the other side has ended the handshake with the alert no_application_protocol. The reason is in the last bits, and an alert of the other side counts from 1000."

	^ (error bitAnd: 16rFFF) = 1120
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
H2LibCrypto >> newMemory [

	^ self newBIO: self memoryMethod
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
