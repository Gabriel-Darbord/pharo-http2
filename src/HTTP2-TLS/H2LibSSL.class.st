"
I am the functions of libssl that my package needs: a context, a connection with its two buffers, the handshake, and reading and writing.

	H2LibSSL uniqueInstance clientMethod

Each of my methods is one function of C, and answers what the function answers. My callers hold OpenSSL with critical:. My names are those that OpenSSL 1.1 and 3 both have.
"
Class {
	#name : 'H2LibSSL',
	#superclass : 'H2OpenSSLLibrary',
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'connection' }
H2LibSSL >> accept: ssl [

	^ self ffiCall: #( int SSL_accept #( void * ssl ) )
]

{ #category : 'context - verifying' }
H2LibSSL >> addClientAuthority: certificate context: context [
	"Only its name, which the server tells its clients, so that they know which certificate to show"

	^ self ffiCall: #( int SSL_CTX_add_client_CA #( void * context , void * certificate ) )
]

{ #category : 'private' }
H2LibSSL >> baseName [

	^ 'libssl'
]

{ #category : 'connection' }
H2LibSSL >> certificateOfSession: session [
	"The one of the other side, or null. It belongs to the session."

	^ self ffiCall: #( void * SSL_SESSION_get0_peer #( void * session ) )
]

{ #category : 'context - verifying' }
H2LibSSL >> certificateStoreOfContext: context [

	^ self ffiCall: #( void * SSL_CTX_get_cert_store #( void * context ) )
]

{ #category : 'connection' }
H2LibSSL >> chainOfConnection: ssl [
	"A stack of all that the other side has sent. For a client, the certificate of the server is the first one. Null when there is none. It belongs to the connection."

	^ self ffiCall: #( void * SSL_get_peer_cert_chain #( void * ssl ) )
]

{ #category : 'context - certificate' }
H2LibSSL >> checkPrivateKeyOfContext: context [

	^ self ffiCall: #( int SSL_CTX_check_private_key #( void * context ) )
]

{ #category : 'context' }
H2LibSSL >> clientMethod [

	^ self ffiCall: #( void * TLS_client_method #( ) )
]

{ #category : 'connection' }
H2LibSSL >> connect: ssl [

	^ self ffiCall: #( int SSL_connect #( void * ssl ) )
]

{ #category : 'connection' }
H2LibSSL >> controlConnection: ssl command: command number: number pointer: pointer [

	^ self ffiCall: #( long SSL_ctrl #( void * ssl , int command , long number , void * pointer ) )
]

{ #category : 'context' }
H2LibSSL >> controlContext: context command: command number: number pointer: pointer [

	^ self ffiCall: #( long SSL_CTX_ctrl #( void * context , int command , long number , void * pointer ) )
]

{ #category : 'connection' }
H2LibSSL >> errorOfConnection: ssl result: result [

	^ self ffiCall: #( int SSL_get_error #( void * ssl , int result ) )
]

{ #category : 'connection' }
H2LibSSL >> freeConnection: ssl [
	"Also frees its two BIO."

	^ self ffiCall: #( void SSL_free #( void * ssl ) )
]

{ #category : 'context' }
H2LibSSL >> freeContext: context [

	^ self ffiCall: #( void SSL_CTX_free #( void * context ) )
]

{ #category : 'context - verifying' }
H2LibSSL >> loadAuthoritiesFile: file directory: directory context: context [

	^ self ffiCall: #( int SSL_CTX_load_verify_locations #( void * context , void * file , void * directory ) )
]

{ #category : 'connection' }
H2LibSSL >> newConnection: context [

	^ self ffiCall: #( void * SSL_new #( void * context ) )
]

{ #category : 'context' }
H2LibSSL >> newContext: method [

	^ self ffiCall: #( void * SSL_CTX_new #( void * method ) )
]

{ #category : 'connection' }
H2LibSSL >> read: ssl into: buffer count: count [

	^ self ffiCall: #( int SSL_read #( void * ssl , void * buffer , int count ) )
]

{ #category : 'connection' }
H2LibSSL >> selectedProtocolInto: pointerHolder size: sizeHolder connection: ssl [

	^ self ffiCall: #( void SSL_get0_alpn_selected #( void * ssl , void * pointerHolder , void * sizeHolder ) )
]

{ #category : 'context' }
H2LibSSL >> serverMethod [

	^ self ffiCall: #( void * TLS_server_method #( ) )
]

{ #category : 'connection' }
H2LibSSL >> sessionOf: ssl [

	^ self ffiCall: #( void * SSL_get_session #( void * ssl ) )
]

{ #category : 'context' }
H2LibSSL >> setCipherList: ciphers context: context [

	^ self ffiCall: #( int SSL_CTX_set_cipher_list #( void * context , void * ciphers ) )
]

{ #category : 'connection' }
H2LibSSL >> setInput: input output: output connection: ssl [

	^ self ffiCall: #( void SSL_set_bio #( void * ssl , void * input , void * output ) )
]

{ #category : 'context' }
H2LibSSL >> setOptions: options context: context [

	^ self ffiCall: #( uint64 SSL_CTX_set_options #( void * context , uint64 options ) )
]

{ #category : 'context' }
H2LibSSL >> setProtocolCallback: callback argument: argument context: context [
	"The callback chooses one of the protocols that the client offers (ALPN)."

	^ self ffiCall: #( void SSL_CTX_set_alpn_select_cb #( void * context , FFICallback callback , void * argument ) )
]

{ #category : 'connection' }
H2LibSSL >> setProtocols: protocols size: size connection: ssl [
	"Answers 0 when it succeeds, as no other function here does."

	^ self ffiCall: #( int SSL_set_alpn_protos #( void * ssl , void * protocols , uint size ) )
]

{ #category : 'context' }
H2LibSSL >> setSecurityLevel: level context: context [

	^ self ffiCall: #( void SSL_CTX_set_security_level #( void * context , int level ) )
]

{ #category : 'context' }
H2LibSSL >> setTicketCount: count context: context [
	"How many tickets a server sends after a handshake of TLS 1.3"

	^ self ffiCall: #( int SSL_CTX_set_num_tickets #( void * context , size_t count ) )
]

{ #category : 'context - verifying' }
H2LibSSL >> setVerifyMode: mode callback: callback context: context [

	^ self ffiCall: #( void SSL_CTX_set_verify #( void * context , int mode , void * callback ) )
]

{ #category : 'connection' }
H2LibSSL >> shutdown: ssl [

	^ self ffiCall: #( int SSL_shutdown #( void * ssl ) )
]

{ #category : 'connection' }
H2LibSSL >> unreadCountOf: ssl [
	"The bytes of the current record that were not read yet."

	^ self ffiCall: #( int SSL_pending #( void * ssl ) )
]

{ #category : 'context - certificate' }
H2LibSSL >> useCertificate: certificate context: context [

	^ self ffiCall: #( int SSL_CTX_use_certificate #( void * context , void * certificate ) )
]

{ #category : 'context - certificate' }
H2LibSSL >> useKey: key context: context [

	^ self ffiCall: #( int SSL_CTX_use_PrivateKey #( void * context , void * key ) )
]

{ #category : 'connection' }
H2LibSSL >> verifyParametersOfConnection: ssl [

	^ self ffiCall: #( void * SSL_get0_param #( void * ssl ) )
]

{ #category : 'context - verifying' }
H2LibSSL >> verifyParametersOfContext: context [

	^ self ffiCall: #( void * SSL_CTX_get0_param #( void * context ) )
]

{ #category : 'connection' }
H2LibSSL >> verifyResultOfConnection: ssl [

	^ self ffiCall: #( long SSL_get_verify_result #( void * ssl ) )
]

{ #category : 'connection' }
H2LibSSL >> versionOf: ssl [
	"The name of the version of TLS, for example TLSv1.3."

	^ (self versionStringOf: ssl) bytesFromCString utf8Decoded
]

{ #category : 'connection' }
H2LibSSL >> versionStringOf: ssl [

	^ self ffiCall: #( void * SSL_get_version #( void * ssl ) )
]

{ #category : 'connection' }
H2LibSSL >> write: ssl from: buffer count: count [

	^ self ffiCall: #( int SSL_write #( void * ssl , void * buffer , int count ) )
]
