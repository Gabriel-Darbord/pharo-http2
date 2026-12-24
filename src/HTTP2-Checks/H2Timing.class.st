"
I measure how long many small requests take when the server needs 20 ms for each: with one connection of HTTP/2, and with Zinc and one or several connections. The server is an H2CheckServer in another image.

	(H2Timing http2: 'http://localhost:8080' zinc: 'http://localhost:8081') run: 1000

The answer is a table in Markdown.
"
Class {
	#name : 'H2Timing',
	#superclass : 'Object',
	#instVars : [
		'http2Url',
		'zincUrl',
		'count'
	],
	#category : 'HTTP2-Checks-Client',
	#package : 'HTTP2-Checks',
	#tag : 'Client'
}

{ #category : 'instance creation' }
H2Timing class >> http2: aUrl zinc: otherUrl [

	^ self new
		  initializeHttp2: aUrl zinc: otherUrl;
		  yourself
]

{ #category : 'private' }
H2Timing >> askZinc: requestCount [

	| client |
	client := ZnClient new
		          url: zincUrl , '/slow';
		          yourself.
	[
		requestCount timesRepeat: [
				client get.
				self check: client response ] ] ensure: [ client close ]
]

{ #category : 'private' }
H2Timing >> check: aZnResponse [

	aZnResponse contents = 'Hello' ifFalse: [ self error: 'Another answer came' ]
]

{ #category : 'initialization' }
H2Timing >> initializeHttp2: aUrl zinc: otherUrl [

	self initialize.
	http2Url := aUrl.
	zincUrl := otherUrl
]

{ #category : 'private' }
H2Timing >> row: aString connections: connectionCount seconds: aNumber on: out [

	out << ('| {1} | {2} | {3} |' format: {
			 aString.
			 connectionCount.
			 (aNumber printShowingDecimalPlaces: 2) }).
	out lf
]

{ #category : 'running' }
H2Timing >> run: anInteger [
	"Zinc lets no more than 32 connections wait to be accepted."

	count := anInteger.
	^ String streamContents: [ :out |
			  (out << '| ' << count asString)
				  << ' requests, 20 ms each | Connections | Seconds |';
				  lf;
				  << '| --- | --- | --- |';
				  lf.
			  self
				  row: 'HTTP/2'
				  connections: 1
				  seconds: self secondsWithHTTP2
				  on: out.
			  #( 1 6 30 ) do: [ :each |
					  self
						  row: 'HTTP/1.1 (Zinc)'
						  connections: each
						  seconds: (self secondsWithZinc: each)
						  on: out ] ]
]

{ #category : 'private' }
H2Timing >> secondsOf: aBlock [

	^ aBlock timeToRun asMilliSeconds / 1000
]

{ #category : 'running' }
H2Timing >> secondsWithHTTP2 [
	"All at once: the client sends as many at the same time as the server takes. The connection is new, as those of Zinc."

	| client |
	client := H2Client to: http2Url.
	^ [ self secondsOf: [ ((1 to: count) collect: [ :each | client getAsync: '/slow' ]) do: [ :each | self check: each value ] ] ]
		  ensure: [ client close ]
]

{ #category : 'running' }
H2Timing >> secondsWithZinc: connectionCount [
	"One process and one ZnClient for each connection."

	| over failure |
	over := Semaphore new.
	^ self secondsOf: [
			  1 to: connectionCount do: [ :index |
					  [
						  [ self askZinc: count + index - 1 // connectionCount ]
							  on: Error
							  do: [ :error | failure := error ].
						  over signal ] fork ].
			  connectionCount timesRepeat: [ over wait ].
			  failure ifNotNil: [ self error: failure description ] ]
]
