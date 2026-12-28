"
I say which servers the client accepts, so that checks/sites.py can compare it with curl.

	(H2SiteCheck of: #( 'example.com' 'tls-v1-2.badssl.com:1012' )) run; report

The report has a line for each server: its name, my verdict and what the client says, with a tab between them. The verdict is about the certificate only:

- accepted: the TLS handshake is finished. What the server answers then does not matter;
- refused: the client does not trust the certificate;
- unknown: it came to no verdict, because the network or the TLS failed before.
"
Class {
	#name : 'H2SiteCheck',
	#superclass : 'Object',
	#instVars : [
		'hosts',
		'verdicts',
		'maximumAtOnce'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2SiteCheck class >> from: aFileName to: otherFileName atOnce: anInteger [
	"Reads one name in each line, and writes the report."

	| report |
	report := (self of: aFileName asFileReference contents substrings)
		          maximumAtOnce: anInteger;
		          run;
		          report.
	otherFileName asFileReference
		ensureDelete;
		writeStreamDo: [ :out | out nextPutAll: report ]
]

{ #category : 'instance creation' }
H2SiteCheck class >> of: aCollection [
	"Names of servers"

	^ self new
		  hosts: aCollection;
		  yourself
]

{ #category : 'private' }
H2SiteCheck >> connectTo: aString [
	"All servers speak HTTP/1.1, and TLS is the same with HTTP/2."

	| parts |
	parts := aString splitOn: $:.
	(H2TLSTransport
		 connectTo: parts first
		 port: (parts size = 1
				  ifTrue: [ 443 ]
				  ifFalse: [ parts last asInteger ])
		 settings: H2ClientTLSSettings new
		 speaking: 'http/1.1'
		 within: self seconds) close
]

{ #category : 'accessing' }
H2SiteCheck >> hosts: aCollection [

	hosts := aCollection
]

{ #category : 'initialization' }
H2SiteCheck >> initialize [

	super initialize.
	maximumAtOnce := 8.
	verdicts := Dictionary new
]

{ #category : 'constants' }
H2SiteCheck >> maximumAtOnce [

	^ maximumAtOnce
]

{ #category : 'accessing' }
H2SiteCheck >> maximumAtOnce: anInteger [

	maximumAtOnce := anInteger
]

{ #category : 'constants' }
H2SiteCheck >> maximumTries [

	^ 5
]

{ #category : 'accessing' }
H2SiteCheck >> report [

	^ String streamContents: [ :out |
			  hosts do: [ :each |
					  | verdict |
					  verdict := verdicts at: each.
					  out
						  nextPutAll: each;
						  tab;
						  nextPutAll: verdict key;
						  tab;
						  nextPutAll: (verdict value collect: [ :char |
										   char isSeparator
											   ifTrue: [ $  ]
											   ifFalse: [ char ] ]);
						  lf ] ]
]

{ #category : 'running' }
H2SiteCheck >> run [
	"Several at once, for a server that does not answer takes long."

	| rest done |
	rest := AtomicSharedQueue new.
	hosts do: [ :each | rest nextPut: each ].
	done := Semaphore new.
	self maximumAtOnce timesRepeat: [
			[
				| host |
				[ (host := rest nextOrNil) isNotNil ] whileTrue: [ verdicts at: host put: (self verdictOf: host) ].
				done signal ] fork ].
	self maximumAtOnce timesRepeat: [ done wait ]
]

{ #category : 'constants' }
H2SiteCheck >> seconds [

	^ 8
]

{ #category : 'private' }
H2SiteCheck >> tryVerdictOf: host [

	^ [
		  self connectTo: host.
		  'accepted' -> '' ]
		  on: H2Error
		  do: [ :error |
				  ((error messageText includesSubstring: 'certificate of the server is refused')
					   ifTrue: [ 'refused' ]
					   ifFalse: [ 'unknown' ]) -> error messageText ]
]

{ #category : 'private' }
H2SiteCheck >> verdictOf: host [
	"badssl.com drops many connections, so I try again. An alert of the server is an answer."

	| verdict |
	self maximumTries timesRepeat: [
			verdict := self tryVerdictOf: host.
			(verdict key ~= 'unknown' or: [ verdict value includesSubstring: 'alert' ]) ifTrue: [ ^ verdict ].
			1 second wait ].
	^ verdict
]
