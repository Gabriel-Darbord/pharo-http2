"
I test how OpenSSL is found, also for the platforms where I do not run. I come from grpc-pharo (GRPCOpenSSLLibraryTest at de98faf).
"
Class {
	#name : 'H2OpenSSLLibraryTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testDoesNotFindAFileThatIsNotThere [

	self assert: (H2LibSSL uniqueInstance fileOfVersion: '0.0') isNil
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testFindsAnInstalledOpenSSLOnWindows [

	| programs |
	programs := FileSystem memory root / 'Program Files'.
	#( 'OpenSSL-Win64' 'FireDaemon OpenSSL 3' 'Pharo' ) do: [ :each | (programs / each) ensureCreateDirectory ].
	self
		assert: ((H2LibSSL uniqueInstance installedDirectoriesIn: programs) collect: [ :each | each relativeTo: programs ])
		equals:
		({ 'OpenSSL-Win64/bin'. 'OpenSSL-Win64'. 'FireDaemon OpenSSL 3/bin'. 'FireDaemon OpenSSL 3' } collect: [ :each |
			 Path from: each ]).
	self assertEmpty: (H2LibSSL uniqueInstance installedDirectoriesIn: programs / 'none')
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testHasATextForAnErrorWithoutAName [

	| crypto |
	crypto := H2LibCrypto uniqueInstance.
	self assert: (crypto textOfUnnamedError: 16r14094460) equals: 'tlsv1 alert no application protocol'.
	self assert: (crypto textOfUnnamedError: 16r14094001) equals: 'error 0x14094001 of OpenSSL'
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testHasOneUserAlsoAfterADeadline [
	"A deadline can stop a process that waits for its turn. The one after it still waits."

	| inside leave done entered |
	inside := Semaphore new.
	leave := Semaphore new.
	done := Semaphore new.
	entered := OrderedCollection new.
	[
		H2OpenSSLLibrary critical: [
				inside signal.
				leave wait ].
		done signal ] forkAt: Processor activePriority + 1.
	inside wait.
	[
		[ H2OpenSSLLibrary critical: [ entered add: 1 ] ] valueWithin: 20 milliSeconds onTimeout: [ entered add: 2 ].
		[
			H2OpenSSLLibrary critical: [ entered add: 3 ].
			done signal ] forkAt: Processor activePriority + 1.
		self assert: entered asArray equals: #( 2 ) ] ensure: [ leave signal ].
	2 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: entered asArray equals: #( 2 3 )
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testLooksBesideTheVirtualMachineFirstOnWindows [

	| candidates |
	candidates := H2LibCrypto uniqueInstance windowsCandidatesOfVersion: '1.1'.
	self assert: candidates first equals: (Smalltalk vm binary parent / 'libcrypto-1_1-x64.dll') fullName.
	candidates do: [ :each | self assert: each asFileReference basename equals: 'libcrypto-1_1-x64.dll' ]
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testLooksInTheSystemFirstOnLinux [
	"The first name has no directory. This also runs on Windows, whose paths have another separator."

	| candidates |
	candidates := H2LibSSL uniqueInstance unixCandidatesOfVersion: '3'.
	self assert: candidates first equals: 'libssl.so.3'.
	candidates allButFirstDo: [ :each |
			self assert: each asFileReference basename equals: 'libssl.so.3'.
			self assert: each asFileReference isAbsolute ]
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testStopsItsUserWhenTheImageIsStartedAgain [
	"The user would go on with addresses that Pharo has made null. An image that was only saved goes on as before."

	| results done |
	results := OrderedCollection new.
	done := Semaphore new.
	#( true false ) do: [ :isImageStarting |
			| leave |
			leave := Semaphore new.
			[
				results add: ([
						 H2OpenSSLLibrary critical: [
								 leave wait.
								 'finished' ] ]
						 on: H2TLSError
						 do: [ :error | error messageText ]).
				done signal ] forkAt: Processor activePriority + 1.
			H2OpenSSLLibrary startUp: isImageStarting.
			leave signal.
			self deny: (done waitTimeoutSeconds: 5) ].
	self assert: results asArray equals: {
			H2TLSError imageRestarted messageText.
			'finished' }
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testTellsWhichFilesItLookedFor [

	self
		should: [ H2OpenSSLLibrary signalNotFound ]
		raise: H2TLSError
		whoseDescriptionIncludes: (H2LibSSL uniqueInstance candidatesOfVersion: '3') first
		description: 'The error names the files'
]

{ #category : 'tests' }
H2OpenSSLLibraryTest >> testTheFileIsOfTheVersionThatItsNameSays [

	| number |
	number := H2LibCrypto uniqueInstance versionNumber.
	self assert: H2OpenSSLLibrary version equals: (number >= 16r30000000
			 ifTrue: [ '3' ]
			 ifFalse: [ '1.1' ])
]
