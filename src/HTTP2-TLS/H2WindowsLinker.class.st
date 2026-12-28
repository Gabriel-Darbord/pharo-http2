"
I tell whether Windows can load a library. H2DynamicLinker does it on the other systems.

	H2WindowsLinker uniqueInstance canLoad: 'C:\Program Files\OpenSSL\bin\libssl-3-x64.dll'

I load it in such a way that Windows looks for what it needs in the directory of the file, beside the program and in the system. Windows would otherwise also look in directories where another program can have put a file.
"
Class {
	#name : 'H2WindowsLinker',
	#superclass : 'FFILibrary',
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'testing' }
H2WindowsLinker >> canLoad: aString [
	"The full path of a library. One that loads stays loaded."

	^ (self
		   loadLibrary: (aString encodeWith: 'utf-16le') , #[ 0 0 ]
		   flags: self searchBesideTheLibrary + self searchDefaultDirectories) isNull not
]

{ #category : 'accessing' }
H2WindowsLinker >> libraryName [

	^ 'kernel32.dll'
]

{ #category : 'private' }
H2WindowsLinker >> loadLibrary: path flags: flags [

	^ self ffiCall: #( void * LoadLibraryExW #( void * path , NULL , uint32 flags ) )
]

{ #category : 'constants' }
H2WindowsLinker >> searchBesideTheLibrary [
	"LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR"

	^ 16r100
]

{ #category : 'constants' }
H2WindowsLinker >> searchDefaultDirectories [
	"LOAD_LIBRARY_SEARCH_DEFAULT_DIRS"

	^ 16r1000
]
