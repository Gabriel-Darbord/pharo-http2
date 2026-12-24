"
I ask a server that answers with errors in its bytes, see checks/hostile.py. Each request has a client and a connection of its own.

	(H2HostileServers to: 'http://localhost:8080') run: 1000

A request must get an answer or an H2Error, within its time. I signal an Error when anything else happens, or when a process is left behind.
"
Class {
	#name : 'H2HostileServers',
	#superclass : 'Object',
	#instVars : [
		'url',
		'outcomes'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2HostileServers class >> to: aUrl [

	^ self new
		  initializeUrl: aUrl;
		  yourself
]

{ #category : 'running' }
H2HostileServers >> ask [
	"The server says nothing after a wrong length, for example. Hence the short time."

	| client |
	client := (H2Client to: url)
		          timeout: 5;
		          timeLimit: 5;
		          yourself.
	^ [
		  [
			  client get: '/'.
			  #answer ]
			  on: Error
			  do: [ :error |
					  (H2Error handles: error)
						  ifTrue: [ #error ]
						  ifFalse: [ error description ] ] ] ensure: [ client closeNow ]
]

{ #category : 'initialization' }
H2HostileServers >> initializeUrl: aUrl [

	self initialize.
	url := aUrl.
	outcomes := Bag new
]

{ #category : 'private' }
H2HostileServers >> noteOutcome: anObject [
	"The processes share the bag."

	[ outcomes add: anObject ] valueUnpreemptively
]

{ #category : 'running' }
H2HostileServers >> run: count [
	"20 at the same time."

	| before over |
	before := H2CheckMemory processCount.
	over := Semaphore new.
	20 timesRepeat: [ [ [ count // 20 timesRepeat: [ self noteOutcome: self ask ] ] ensure: [ over signal ] ] fork ].
	20 timesRepeat: [ over wait ].
	self waitForProcesses: before.
	(outcomes asSet copyWithoutAll: #( answer error )) ifNotEmpty: [ :others |
		self error: 'Not every request got an answer or an H2Error: ' , others asArray printString ].
	^ '{1} answers, {2} errors, nothing else, no process left' format: {
			  (outcomes occurrencesOf: #answer).
			  (outcomes occurrencesOf: #error) }
]

{ #category : 'private' }
H2HostileServers >> waitForProcesses: count [

	100 timesRepeat: [
			H2CheckMemory processCount <= count ifTrue: [ ^ self ].
			(Delay forMilliseconds: 100) wait ].
	self error: 'Processes are left behind'
]
