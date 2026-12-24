"
I am one exchange over HTTP/1.1, with a server that does not speak HTTP/2. An H2Exchange uses me when its client was asked to #fallBackToZinc.

Zinc writes the request and reads the answer. The connection is mine and serves this exchange only. It is opened as those for HTTP/2 are, so the certificate of the server is checked in the same way.

- done: signaled when the headers of the answer have come, or when they never will;
- failure: why there is no answer.
"
Class {
	#name : 'H2ZincCall',
	#superclass : 'Object',
	#instVars : [
		'client',
		'request',
		'deadline',
		'transport',
		'channel',
		'response',
		'failure',
		'done',
		'isCancelled'
	],
	#category : 'HTTP2-Client-Zinc',
	#package : 'HTTP2-Client',
	#tag : 'Zinc'
}

{ #category : 'instance creation' }
H2ZincCall class >> client: anH2Client request: aZnRequest milliseconds: anIntegerOrNil [
	"The last argument is the time for all of me, nil for no limit."

	^ self basicNew initializeClient: anH2Client request: aZnRequest milliseconds: anIntegerOrNil
]

{ #category : 'accessing' }
H2ZincCall >> asZnResponse [
	"Waits for the headers of the answer. The body still has to be read."

	done wait.
	done signal. "for the next one that asks"
	isCancelled ifTrue: [ (H2StreamEnded code: H2ErrorCode cancel text: 'The request was cancelled') signal ].
	failure ifNotNil: [ failure signalAgain ].
	^ response
]

{ #category : 'closing' }
H2ZincCall >> cancel [

	isCancelled := true.
	self close
]

{ #category : 'closing' }
H2ZincCall >> close [

	transport ifNotNil: [ transport closeSoon ]
]

{ #category : 'running' }
H2ZincCall >> exchangeHeaders [
	"Up to the body of the answer."

	| out |
	transport := client openTransportSpeaking: 'http/1.1'.
	isCancelled ifTrue: [ ^ self close ].
	channel := H2TransportChannel on: transport timeout: client timeout deadline: deadline.
	out := H2BodyWriteStream on: channel.
	request writeOn: out.
	out flush.
	channel := H2BodyReadStream on: channel.
	[ (response := ZnResponse readHeaderFrom: channel) isInformational ] whileTrue
]

{ #category : 'private' }
H2ZincCall >> failureFor: anError [
	"What does not come from this library comes from Zinc or from the network."

	^ (anError isKindOf: H2Error)
		  ifTrue: [ anError ]
		  ifFalse: [
				  H2TransportError new
					  messageText: 'The exchange over HTTP/1.1 failed: ' , anError description;
					  yourself ]
]

{ #category : 'private' }
H2ZincCall >> hasBody [

	^ (request method = #HEAD or: [ response isNoContent or: [ response isNotModified ] ]) not
]

{ #category : 'initialization' }
H2ZincCall >> initializeClient: anH2Client request: aZnRequest milliseconds: anIntegerOrNil [
	"My own copy of the headers says that the connection ends with the answer."

	self initialize.
	client := anH2Client.
	request := aZnRequest copy.
	request headers at: 'Host' ifAbsent: [ request headers at: 'Host' put: client url authority ].
	request headers at: 'Connection' put: 'close'.
	anIntegerOrNil ifNotNil: [ deadline := Time millisecondClockValue + anIntegerOrNil ].
	done := Semaphore new.
	isCancelled := false
]

{ #category : 'reading' }
H2ZincCall >> readInto: aZnResponse [
	"Waits for the whole body."

	[ self hasBody ifTrue: [ self readingDo: [ aZnResponse readEntityFrom: channel ] ] ] ensure: [ self close ]
]

{ #category : 'private' }
H2ZincCall >> readingDo: aBlock [
	"The errors of Zinc for a limit stay as they are."

	aBlock
		on: NetworkError , ZnParseError
		do: [ :error | (self failureFor: error) signalAgain ]
]

{ #category : 'running' }
H2ZincCall >> run [

	[
		[ self exchangeHeaders ]
			on: Error
			do: [ :error |
					failure := self failureFor: error.
					self close ] ] ensure: [ done signal ]
]

{ #category : 'running' }
H2ZincCall >> start [

	[ self run ] newProcess
		priority: Processor activePriority;
		name: 'HTTP/1.1 request';
		resume
]

{ #category : 'reading' }
H2ZincCall >> streamInto: aZnResponse [
	"Who reads the body closes its stream."

	self hasBody ifFalse: [ ^ self close ].
	self readingDo: [
			aZnResponse entity: ((aZnResponse entityReaderOn: channel)
					 streaming;
					 readEntity) ]
]
