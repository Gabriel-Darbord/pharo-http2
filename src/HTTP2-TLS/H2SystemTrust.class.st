"
I ask the system whether it trusts the certificate of a server, on macOS and on Windows. My subclasses are H2MacTrust and H2WindowsTrust.

	trust := H2SystemTrust current. ""nil on Linux, where the authorities are files that OpenSSL reads""
	trust refusalOf: { certificate. intermediate } from: 'example.com' within: 10. ""nil: it is trusted""

The certificates are bytes (DER), the one of the server first. The answer is a text that says why the system refuses them, or nil.

A list of authorities is not enough on these two systems. A user can distrust an authority, or trust it for one name only. The system can stop to trust what an authority signs after some day. And it fetches an authority that it does not have yet. Only the system knows all this, so I give it the question and not OpenSSL the list.

The system can use the network before it answers. So a thread of its own asks, and the image goes on meanwhile. Who asks waits as long as it says and not longer. A question that nobody waits for any more still ends by itself, and then gives back its memory.

- judging: the function of the system that takes long. I do not call it through uFFI, which knows only one thread for each library;
- idleWorkers, on the side of the class: the threads that have nothing to do. There are as many as there were questions at the same time.
- judges, on the side of the class: the processes that ask now. When the image was saved meanwhile and starts again, they get an error instead of going on.

"
Class {
	#name : 'H2SystemTrust',
	#superclass : 'FFILibrary',
	#instVars : [
		'judging'
	],
	#classInstVars : [
		'idleWorkers',
		'judges',
		'judgesMutex'
	],
	#category : 'HTTP2-TLS-System',
	#package : 'HTTP2-TLS',
	#tag : 'System'
}

{ #category : 'accessing' }
H2SystemTrust class >> current [
	"Answers nil when the authorities of this system are files."

	^ self subclasses detect: [ :each | each isOfThisPlatform ] ifFound: [ :each | each uniqueInstance ] ifNone: [ nil ]
]

{ #category : 'private' }
H2SystemTrust class >> idleWorkers [

	^ idleWorkers ifNil: [ idleWorkers := AtomicSharedQueue new ]
]

{ #category : 'class initialization' }
H2SystemTrust class >> initialize [

	judges := IdentitySet new.
	judgesMutex := Semaphore forMutualExclusion.
	SessionManager default registerSystemClassNamed: self name
]

{ #category : 'testing' }
H2SystemTrust class >> isOfThisPlatform [

	^ self subclassResponsibility
]

{ #category : 'system startup' }
H2SystemTrust class >> startUp: isImageStarting [
	"The threads and the memory of the system are gone. A process that was asking would go on without them, and the system would end the program. This runs before any other process does."

	isImageStarting ifFalse: [ ^ self ].
	idleWorkers := nil.
	judges do: [ :each | each signalException: H2TLSError imageRestarted ]
]

{ #category : 'class initialization' }
H2SystemTrust class >> unload [

	SessionManager default unregisterClassNamed: self name
]

{ #category : 'private' }
H2SystemTrust class >> whileJudging: aBlock [
	"So startUp: finds the process that asks."

	| process |
	process := Processor activeProcess.
	judgesMutex critical: [ judges add: process ].
	^ aBlock ensure: [ judgesMutex critical: [ judges remove: process ] ]
]

{ #category : 'private' }
H2SystemTrust class >> withWorker: aBlock [
	"A worker is a thread. Two questions at once have two, so that a server whose certificate takes long to judge holds up no other."

	| workers worker |
	workers := H2SystemTrust idleWorkers.
	worker := workers nextOrNil ifNil: [ TFWorker named: 'HTTP2 trust ' , UUID new asString ].
	^ [ aBlock value: worker ] ensure: [ workers nextPut: worker ]
]

{ #category : 'private' }
H2SystemTrust >> judge: certificates from: serverName [
	"An error here must not trust anybody."

	^ [ H2SystemTrust whileJudging: [ self judgementOf: certificates from: serverName ] ]
		  on: Error
		  do: [ :error | 'the system cannot be asked: ' , error description ]
]

{ #category : 'private' }
H2SystemTrust >> judgeWith: anArray [
	"The arguments of the function. Those that are memory do not move, for the image goes on meanwhile."

	^ self class withWorker: [ :worker | worker invokeFunction: self judging withArguments: anArray ]
]

{ #category : 'private' }
H2SystemTrust >> judgementOf: certificates from: serverName [
	"Takes as long as the system takes. Answers a text or nil."

	^ self subclassResponsibility
]

{ #category : 'private' }
H2SystemTrust >> judging [
	"The function of the system that can use the network"

	^ judging ifNil: [ judging := self newJudging ]
]

{ #category : 'private' }
H2SystemTrust >> newJudging [

	^ self subclassResponsibility
]

{ #category : 'judging' }
H2SystemTrust >> refusalOf: certificates from: serverName within: seconds [
	"Answers why the system does not trust them, or nil when it does. When it does not answer in time, they are not trusted.
	Nobody may stop a thread of the system, so a process of its own waits for it."

	| answer hasAnswered |
	hasAnswered := Semaphore new.
	answer := 'the system has not answered within {1} s' format: { seconds }.
	[
		| judgement |
		judgement := self judge: certificates from: serverName.
		answer := judgement.
		hasAnswered signal ] forkNamed: 'HTTP/2 asks the system about a certificate'.
	hasAnswered waitTimeoutMilliseconds: (seconds * 1000) ceiling.
	^ answer
]
