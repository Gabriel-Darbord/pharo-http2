"
I am the functions of Core Foundation that H2MacTrust needs: strings, bytes, lists and errors of macOS.

	string := H2CoreFoundation uniqueInstance newString: 'example.com'.
	H2CoreFoundation uniqueInstance textOf: string. ""'example.com'""
	H2CoreFoundation uniqueInstance release: string

Who asks for something new releases it.
"
Class {
	#name : 'H2CoreFoundation',
	#superclass : 'FFILibrary',
	#category : 'HTTP2-TLS-System',
	#package : 'HTTP2-TLS',
	#tag : 'System'
}

{ #category : 'lists' }
H2CoreFoundation >> add: object to: array [

	^ self ffiCall: #( void CFArrayAppendValue #( void * array , void * object ) )
]

{ #category : 'errors' }
H2CoreFoundation >> codeOf: error [

	^ self ffiCall: #( long CFErrorGetCode #( void * error ) )
]

{ #category : 'errors' }
H2CoreFoundation >> descriptionOf: error [
	"A string, in the language of the user"

	^ self ffiCall: #( void * CFErrorCopyDescription #( void * error ) )
]

{ #category : 'accessing' }
H2CoreFoundation >> libraryName [
	"The system has no such file any more, and still loads it by this name."

	^ '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation'
]

{ #category : 'lists' }
H2CoreFoundation >> newArray [
	"Keeps what is added until it is released itself"

	^ self newArray: 0 keepingWith: (ExternalAddress loadSymbol: 'kCFTypeArrayCallBacks' module: self libraryName)
]

{ #category : 'private' }
H2CoreFoundation >> newArray: capacity keepingWith: callbacks [

	^ self ffiCall: #( void * CFArrayCreateMutable #( NULL , long capacity , void * callbacks ) )
]

{ #category : 'bytes' }
H2CoreFoundation >> newData: bytes size: size [
	"Holds a copy of them"

	^ self ffiCall: #( void * CFDataCreate #( NULL , void * bytes , long size ) )
]

{ #category : 'strings' }
H2CoreFoundation >> newString: aString [
	"Null when there is no memory left"

	| bytes |
	bytes := aString utf8Encoded.
	^ self newString: bytes size: bytes size encoding: self utf8
]

{ #category : 'private' }
H2CoreFoundation >> newString: bytes size: size encoding: encoding [

	^ self ffiCall: #( void * CFStringCreateWithBytes #( NULL , void * bytes , long size , uint32 encoding , uint8 0 ) )
]

{ #category : 'releasing' }
H2CoreFoundation >> release: object [
	"Null is left alone, for the system would stop the program."

	object isNull ifFalse: [ self releaseObject: object ]
]

{ #category : 'private' }
H2CoreFoundation >> releaseObject: object [

	^ self ffiCall: #( void CFRelease #( void * object ) )
]

{ #category : 'private' }
H2CoreFoundation >> string: string into: buffer size: size encoding: encoding [

	^ self ffiCall: #( uint8 CFStringGetCString #( void * string , void * buffer , long size , uint32 encoding ) )
]

{ #category : 'strings' }
H2CoreFoundation >> textOf: string [
	"A part of a character at the end is lost, when the text is longer than the buffer."

	| buffer |
	buffer := ByteArray new: 4096.
	(self
		 string: string
		 into: buffer
		 size: buffer size
		 encoding: self utf8) = 0 ifTrue: [ ^ '' ].
	^ (buffer copyUpTo: 0) utf8Decoded
]

{ #category : 'errors' }
H2CoreFoundation >> textOfError: error [

	| description |
	description := self descriptionOf: error.
	^ [ self textOf: description ] ensure: [ self release: description ]
]

{ #category : 'constants' }
H2CoreFoundation >> utf8 [
	"kCFStringEncodingUTF8"

	^ 16r08000100
]
