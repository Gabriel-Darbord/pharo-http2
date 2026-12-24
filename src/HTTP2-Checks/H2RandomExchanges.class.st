"
I run many H2RandomExchanges against one server. Every 50 of them have a connection of their own, with windows of random sizes on both sides, and up to 20 run at the same time.

	(H2RandomExchanges to: 'https://localhost:8443' authorities: 'authority.pem')
		seed: 1;
		run: 1000

The answer says what happened. When an exchange failed I signal an Error instead, with the seed in it.
"
Class {
	#name : 'H2RandomExchanges',
	#superclass : 'Object',
	#instVars : [
		'url',
		'tlsSettings',
		'random',
		'outcomes',
		'failures',
		'bodyBytes'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2RandomExchanges class >> to: aUrl [

	^ self to: aUrl authorities: nil
]

{ #category : 'instance creation' }
H2RandomExchanges class >> to: aUrl authorities: aFileNameOrNil [

	^ self new
		  initializeUrl: aUrl authorities: aFileNameOrNil;
		  yourself
]

{ #category : 'private' }
H2RandomExchanges >> askForWindow: anInteger [
	"The next connections have it."

	| client |
	client := self newClient.
	[
		client get: ('/limits?stream={1}&connection={2}' format: {
					 anInteger.
					 (65535 + (self randomWindowFrom: 1)) }) ] ensure: [ client close ]
]

{ #category : 'accessing' }
H2RandomExchanges >> failures [

	^ failures
]

{ #category : 'initialization' }
H2RandomExchanges >> initializeUrl: aUrl authorities: aFileNameOrNil [

	self initialize.
	url := aUrl.
	tlsSettings := H2ClientTLSSettings new certificateAuthoritiesFile: aFileNameOrNil.
	outcomes := Bag new.
	failures := OrderedCollection new.
	bodyBytes := 0.
	self seed: 1
]

{ #category : 'private' }
H2RandomExchanges >> newClient [

	^ (H2Client to: url)
		  tlsSettings: tlsSettings;
		  timeLimit: 120;
		  yourself
]

{ #category : 'private' }
H2RandomExchanges >> newExchanges: count on: aClient maximumSize: anInteger [
	"A tiny window with a large body would only measure patience."

	^ (1 to: count) collect: [ :each |
		  H2RandomExchange client: aClient random: (Random seed: (random nextInteger: 1000000000)) maximumSize: anInteger ]
]

{ #category : 'private' }
H2RandomExchanges >> noteResultOf: anExchange [

	bodyBytes := bodyBytes + anExchange bodySize.
	anExchange failure ifNil: [ outcomes add: anExchange outcome ] ifNotNil: [ :failure | failures add: failure ]
]

{ #category : 'running' }
H2RandomExchanges >> randomWindowFrom: smallest [
	"To a megabyte."

	^ (smallest ln + ((1048576 / smallest) ln * random next)) exp rounded
]

{ #category : 'running' }
H2RandomExchanges >> run: anInteger [

	anInteger // 50 timesRepeat: [ self runConnection: 50 ].
	failures ifNotEmpty: [
			self error: ('{1} exchanges failed, the first ones with: {2}' format: {
						 failures size.
						 (', ' join: (failures first: (10 min: failures size))) }) ].
	^ self summary
]

{ #category : 'private' }
H2RandomExchanges >> runAll: exchanges [

	| waiting workers over |
	waiting := AtomicSharedQueue new.
	exchanges do: [ :each | waiting nextPut: each ].
	workers := random nextInteger: 20.
	over := Semaphore new.
	workers timesRepeat: [
			[
				[
					| next |
					[ (next := waiting nextOrNil) isNil ] whileFalse: [ next run ] ] ensure: [ over signal ] ] fork ].
	workers timesRepeat: [ over wait ].
	exchanges do: [ :each | self noteResultOf: each ]
]

{ #category : 'running' }
H2RandomExchanges >> runConnection: count [
	"Every other connection has windows that let large bodies through."

	| client serverWindow smallest |
	smallest := random next < 0.5
		            ifTrue: [ 1 ]
		            ifFalse: [ 65536 ].
	serverWindow := self randomWindowFrom: smallest.
	self askForWindow: serverWindow.
	client := self newClient.
	client limits
		streamWindow: (self randomWindowFrom: smallest);
		connectionWindow: 65535 + (self randomWindowFrom: 1).
	[
		self runAll: (self
				 newExchanges: count
				 on: client
				 maximumSize: ((serverWindow min: client limits streamWindow) * 100 min: H2RandomExchange maximumSize)) ] ensure: [
		client close ]
]

{ #category : 'accessing' }
H2RandomExchanges >> seed: anInteger [

	random := Random seed: anInteger
]

{ #category : 'running' }
H2RandomExchanges >> summary [

	^ '{1} exchanges complete, {2} cancelled by the client, {3} aborted by the server, 0 failures; {4} MB of bodies each way'
		  format: {
				  (outcomes occurrencesOf: #complete).
				  (outcomes occurrencesOf: #cancelled).
				  (outcomes occurrencesOf: #aborted).
				  (bodyBytes // 1000000) }
]
