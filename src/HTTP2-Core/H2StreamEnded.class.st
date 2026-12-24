"
I say that a stream has ended before its messages were complete: one side has reset it, or the connection is gone. Who reads or writes a body of that stream gets me.

My code is one of H2ErrorCode. #isUnprocessed is true when the other side surely did nothing with the request, so that it can be sent again.
"
Class {
	#name : 'H2StreamEnded',
	#superclass : 'H2Error',
	#instVars : [
		'code',
		'isUnprocessed'
	],
	#category : 'HTTP2-Core-Errors',
	#package : 'HTTP2-Core',
	#tag : 'Errors'
}

{ #category : 'instance creation' }
H2StreamEnded class >> code: anInteger text: aString [

	^ self new
		  code: anInteger;
		  messageText: aString;
		  yourself
]

{ #category : 'instance creation' }
H2StreamEnded class >> unprocessedCode: anInteger text: aString [
	"The other side has done nothing with the request."

	^ (self code: anInteger text: aString) beUnprocessed
]

{ #category : 'converting' }
H2StreamEnded >> asUnprocessed [

	^ (self class code: code text: messageText) beUnprocessed
]

{ #category : 'initialization' }
H2StreamEnded >> beUnprocessed [

	isUnprocessed := true
]

{ #category : 'accessing' }
H2StreamEnded >> code [

	^ code
]

{ #category : 'accessing' }
H2StreamEnded >> code: anInteger [

	code := anInteger
]

{ #category : 'initialization' }
H2StreamEnded >> initialize [

	super initialize.
	isUnprocessed := false
]

{ #category : 'testing' }
H2StreamEnded >> isUnprocessed [

	^ isUnprocessed
]

{ #category : 'testing' }
H2StreamEnded >> mayBeRepeated [
	"Whether the same request can have a better end on another connection."

	^ self needsHTTP11 not
]

{ #category : 'testing' }
H2StreamEnded >> needsHTTP11 [

	^ code = H2ErrorCode http11Required
]

{ #category : 'signaling' }
H2StreamEnded >> signalAgain [
	"One end can be told to several processes, and an exception is signaled once. So each of them gets a copy."

	| copy |
	copy := self class code: code text: messageText.
	isUnprocessed ifTrue: [ copy beUnprocessed ].
	^ copy signal
]
