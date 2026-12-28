"
I find OpenSSL, for my subclasses that call its two libraries: H2LibSSL and H2LibCrypto.

	H2OpenSSLLibrary version. ""'3', or '1.1'""
	H2OpenSSLLibrary critical: [ H2LibSSL uniqueInstance ... ]

I look for a file whose name says its version, and never for a plain libssl: on Linux the virtual machine has such a file of OpenSSL 1.0, and on macOS the system stops a program that loads its own. Both libraries always have the same version.

- macOS: the files that the virtual machine brings. Pharo also looks beside the image, and in the directories of Homebrew when the virtual machine has none.
- Linux: OpenSSL 3 of the system first, because the system keeps it up to date. Then OpenSSL 1.1, which the virtual machine brings.
- Windows: OpenSSL 3 beside the virtual machine, or installed in the directory of the programs. Then OpenSSL 1.1, which the virtual machine brings.

OpenSSL keeps its errors in one list for each thread, and all processes of Pharo run in one thread. So a call and the question why it failed belong together, in one block given to critical:. Such a block never waits for the network, and signals no error. When the image is saved in the middle of it and started again, it ends with an H2TLSError, for the memory of OpenSSL is gone.

"
Class {
	#name : 'H2OpenSSLLibrary',
	#superclass : 'FFILibrary',
	#classVars : [
		'Lock'
	],
	#category : 'HTTP2-TLS-OpenSSL',
	#package : 'HTTP2-TLS',
	#tag : 'OpenSSL'
}

{ #category : 'executing' }
H2OpenSSLLibrary class >> critical: aBlock [
	"One process at a time, for all connections. See the comment of the class."

	^ Lock critical: aBlock
]

{ #category : 'class initialization' }
H2OpenSSLLibrary class >> initialize [
	"A deadline can stop a process that waits for the lock, which a Mutex does not allow."

	Lock := H2Lock new.
	SessionManager default registerSystemClassNamed: self name
]

{ #category : 'finding' }
H2OpenSSLLibrary class >> libraries [

	^ {
		  H2LibCrypto uniqueInstance.
		  H2LibSSL uniqueInstance }
]

{ #category : 'finding' }
H2OpenSSLLibrary class >> signalNotFound [

	| candidates |
	candidates := self versions flatCollect: [ :each | H2LibSSL uniqueInstance candidatesOfVersion: each ].
	H2TLSError signal:
		('No OpenSSL was found, which https needs. These files were looked for: {1}' format: { (', ' join: candidates) })
]

{ #category : 'system startup' }
H2OpenSSLLibrary class >> startUp: isImageStarting [
	"The process that held OpenSSL when the image was saved would go on with addresses that Pharo has made null, and OpenSSL would end the program. This runs before any other process does."

	isImageStarting ifTrue: [ Lock stopOwnerWith: H2TLSError imageRestarted ]
]

{ #category : 'class initialization' }
H2OpenSSLLibrary class >> unload [

	SessionManager default unregisterClassNamed: self name
]

{ #category : 'finding' }
H2OpenSSLLibrary class >> version [
	"The first version that has both libraries"

	^ self versions
		  detect: [ :each | self libraries allSatisfy: [ :library | (library fileOfVersion: each) isNotNil ] ]
		  ifNone: [ self signalNotFound ]
]

{ #category : 'finding' }
H2OpenSSLLibrary class >> versions [
	"The best first"

	^ #( '3' '1.1' )
]

{ #category : 'private' }
H2OpenSSLLibrary >> baseName [

	^ self subclassResponsibility
]

{ #category : 'private' }
H2OpenSSLLibrary >> canLoad: aString [

	^ OSPlatform current isWindows
		  ifTrue: [ aString asFileReference exists and: [ H2WindowsLinker uniqueInstance canLoad: aString ] ]
		  ifFalse: [ H2DynamicLinker uniqueInstance canLoad: aString ]
]

{ #category : 'private' }
H2OpenSSLLibrary >> candidatesOfVersion: aString [

	| platform |
	platform := OSPlatform current.
	platform isMacOS ifTrue: [ ^ self macCandidatesOfVersion: aString ].
	platform isWindows ifTrue: [ ^ self windowsCandidatesOfVersion: aString ].
	^ self unixCandidatesOfVersion: aString
]

{ #category : 'private' }
H2OpenSSLLibrary >> fileOfVersion: aString [
	"Answers nil when there is none."

	^ (self candidatesOfVersion: aString) detect: [ :each | self canLoad: each ] ifNone: [ nil ]
]

{ #category : 'private' }
H2OpenSSLLibrary >> installedDirectoriesIn: aFileReference [
	"The installers of OpenSSL do not agree about the name of their directory, but OpenSSL is a part of it. The libraries are in it or in its bin."

	| installed |
	aFileReference exists ifFalse: [ ^ #(  ) ].
	installed := aFileReference directories select: [ :each | each basename includesSubstring: 'openssl' caseSensitive: false ].
	^ (installed sorted: [ :a :b | a basename > b basename ]) asArray flatCollect: [ :each |
			  {
				  (each / 'bin').
				  each } ]
]

{ #category : 'accessing' }
H2OpenSSLLibrary >> libraryName [

	^ self fileOfVersion: self class version
]

{ #category : 'private' }
H2OpenSSLLibrary >> macCandidatesOfVersion: aString [

	^ FFIMacLibraryFinder new paths collect: [ :each |
			  (each / ('{1}.{2}.dylib' format: {
					    self baseName.
					    aString })) fullName ]
]

{ #category : 'private' }
H2OpenSSLLibrary >> unixCandidatesOfVersion: aString [
	"A name without a directory is looked up as the system does it."

	| name |
	name := '{1}.so.{2}' format: {
			        self baseName.
			        aString }.
	^ {
		  name.
		  (Smalltalk vm binary parent / name) fullName.
		  (Smalltalk vm binary parent / 'lib' / name) fullName }
]

{ #category : 'private' }
H2OpenSSLLibrary >> windowsCandidatesOfVersion: aString [
	"Always full paths, for with a name alone Windows would also look in directories where another program can have put a file."

	| name |
	name := '{1}-{2}-x64.dll' format: {
			        self baseName.
			        (aString copyReplaceAll: '.' with: '_') }.
	^ self windowsDirectories collect: [ :each | (each / name) fullName ]
]

{ #category : 'private' }
H2OpenSSLLibrary >> windowsDirectories [
	"Only an administrator can write in the directory of the programs."

	| programs |
	programs := OSEnvironment current at: 'ProgramFiles' ifAbsent: [ 'C:\Program Files' ].
	^ { Smalltalk vm binary parent } , (self installedDirectoriesIn: programs asFileReference)
]
