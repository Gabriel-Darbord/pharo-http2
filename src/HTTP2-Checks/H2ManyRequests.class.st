"
I send many requests over one connection, and look ten times at the memory of both sides. The server is an H2CheckServer in another image.

	(H2ManyRequests to: 'http://localhost:8080') run: 100000

The answer is a table in Markdown. When the memory of one side keeps growing after the first tenth, I signal an Error instead.
"
Class {
	#name : 'H2ManyRequests',
	#superclass : 'Object',
	#instVars : [
		'client',
		'memories'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2ManyRequests class >> to: aUrl [

	^ self new
		  initializeUrl: aUrl;
		  yourself
]

{ #category : 'private' }
H2ManyRequests >> askForMany: count [

	((1 to: count) collect: [ :each | client getAsync: '/' ]) do: [ :each |
		each value contents = 'Hello' ifFalse: [ self error: 'Another answer came' ] ]
]

{ #category : 'private' }
H2ManyRequests >> check [

	{
		(memories last key - memories first key).
		(memories last value - memories first value) } do: [ :growth |
			growth > 1000000 ifTrue: [
					self error: ('The memory grew by {1} bytes: {2}' format: {
								 growth.
								 memories asArray }) ] ]
]

{ #category : 'initialization' }
H2ManyRequests >> initializeUrl: aUrl [

	self initialize.
	client := H2Client to: aUrl.
	memories := OrderedCollection new
]

{ #category : 'private' }
H2ManyRequests >> measure [

	| state |
	state := STONJSON fromString: (client get: '/state') contents.
	memories add: H2CheckMemory used -> (state at: 'memory')
]

{ #category : 'private' }
H2ManyRequests >> megabytes: anInteger [

	^ anInteger / 1000000 printShowingDecimalPlaces: 2
]

{ #category : 'running' }
H2ManyRequests >> run: count [
	"In groups of 100 at the same time."

	[
		10 timesRepeat: [
				count // 1000 timesRepeat: [ self askForMany: 100 ].
				self measure ] ] ensure: [ client close ].
	self check.
	^ self tableFor: count
]

{ #category : 'private' }
H2ManyRequests >> tableFor: count [

	^ String streamContents: [ :out |
			  out
				  << '| Requests | Client (MB) | Server (MB) |';
				  lf;
				  << '| --- | --- | --- |';
				  lf.
			  memories doWithIndex: [ :each :index |
					  out << ('| {1} | {2} | {3} |' format: {
							   (count // 10 * index).
							   (self megabytes: each key).
							   (self megabytes: each value) }).
					  out lf ] ]
]
