"
I hold the address of something that OpenSSL allocated for an object, and free it once: when I am asked to, or after the object is garbage collected.

	handle := H2OpenSSLHandle
		          on: H2LibSSL uniqueInstance newContext
		          library: H2LibSSL uniqueInstance
		          freeSelector: #freeContext:
		          owner: anObject.
	handle isFree. ""false""
	handle free

I do not know my owner, for it would then never be collected. In an image that was saved and started again, Pharo makes every address null. Then I am free too, for that memory belonged to a process that has ended.
"
Class {
	#name : 'H2OpenSSLHandle',
	#superclass : 'Object',
	#instVars : [
		'address',
		'library',
		'freeSelector'
	],
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'instance creation' }
H2OpenSSLHandle class >> on: anExternalAddress library: aLibrary freeSelector: aSelector owner: anObject [

	| handle |
	handle := self new
		          setAddress: anExternalAddress library: aLibrary freeSelector: aSelector;
		          yourself.
	anObject finalizationRegistry add: anObject finalizer: handle.
	^ handle
]

{ #category : 'accessing' }
H2OpenSSLHandle >> address [

	^ address
]

{ #category : 'finalization' }
H2OpenSSLHandle >> finalize [

	self free
]

{ #category : 'freeing' }
H2OpenSSLHandle >> free [
	"When the image is started again in the middle of this, the memory is gone and nothing is left to do."

	[
		H2OpenSSLLibrary critical: [
				self isFree ifFalse: [
						library perform: freeSelector with: address.
						address beNull ] ] ]
		on: H2TLSError
		do: [ :error | self isFree ifFalse: [ error pass ] ]
]

{ #category : 'testing' }
H2OpenSSLHandle >> isFree [

	^ address isNull
]

{ #category : 'initialization' }
H2OpenSSLHandle >> setAddress: anExternalAddress library: aLibrary freeSelector: aSelector [

	address := anExternalAddress.
	library := aLibrary.
	freeSelector := aSelector
]
