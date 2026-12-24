"
I tell whether the system can load a library, on macOS and Linux.

	H2DynamicLinker uniqueInstance canLoad: 'libssl.so.3'

A call through uFFI does not tell it. When the virtual machine cannot load a library, it looks for the function in all that is loaded already, and can find it in a library of another version.
"
Class {
	#name : 'H2DynamicLinker',
	#superclass : 'FFILibrary',
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'testing' }
H2DynamicLinker >> canLoad: aString [
	"The name or the path of a library. One that loads stays loaded."

	^ (self dlopen: aString utf8Encoded , #[ 0 ] flags: self resolveNow) isNull not
]

{ #category : 'private' }
H2DynamicLinker >> dlopen: path flags: flags [

	^ self ffiCall: #( void * dlopen #( void * path , int flags ) )
]

{ #category : 'accessing' }
H2DynamicLinker >> libraryName [
	"dlopen is in the virtual machine itself, or in what it is linked with."

	^ nil
]

{ #category : 'constants' }
H2DynamicLinker >> resolveNow [
	"RTLD_NOW, the same number on macOS and Linux"

	^ 2
]
