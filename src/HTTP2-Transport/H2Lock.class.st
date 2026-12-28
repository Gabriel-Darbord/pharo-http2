"
I let one process in at a time, as a Mutex does. The process that is in can enter again.

	| lock |
	lock := H2Lock new.
	lock critical: [ 3 + 4 ]

A process that waits for me holds nothing, so a time limit can stop it at any moment. A Mutex does not allow that: a wait that #valueWithin:onTimeout: stops gives back a turn that it never had, and from then on two processes can be in.

The owner says who is in, and only the owner takes it away. The semaphore only wakes those who wait, and each of them looks again. So a signal too many does no harm.

Who waits goes before who comes. While the one that I woke has not run yet, the owner is the semaphore itself: only a process that has waited may then enter. Without that, processes that come and go quickly wake the others for nothing.
"
Class {
	#name : 'H2Lock',
	#superclass : 'Object',
	#instVars : [
		'owner',
		'released'
	],
	#category : 'HTTP2-Transport-Support',
	#package : 'HTTP2-Transport',
	#tag : 'Support'
}

{ #category : 'mutual exclusion' }
H2Lock >> critical: aBlock [
	"Answers the value of the block. Processes change only at a message that is really sent or at the end of a loop, and ifNil:, or:, and: and == are none. So nobody comes between finding no owner and becoming it, nor between finding another owner and the wait.
	One that is stopped can have used up the signal that was to wake somebody, so it wakes the next one too."

	| process |
	process := Processor activeProcess.
	owner == process ifTrue: [ ^ aBlock value ].
	^ [
		  | isAwake |
		  isAwake := false.
		  [
			  (owner == nil or: [ isAwake and: [ owner == released ] ]) ifTrue: [ owner := process ].
			  owner == process ] whileFalse: [
				  released wait.
				  isAwake := true ].
		  aBlock value ] ensure: [
			  (owner == process or: [ owner == released ]) ifTrue: [ owner := nil ].
			  released isEmpty ifFalse: [
					  owner ifNil: [ owner := released ].
					  released signal ] ]
]

{ #category : 'initialization' }
H2Lock >> initialize [

	super initialize.
	released := Semaphore new
]

{ #category : 'testing' }
H2Lock >> isHeldByActiveProcess [

	^ owner == Processor activeProcess
]

{ #category : 'stopping' }
H2Lock >> stopOwnerWith: anException [
	"The process that is in gets this error where it is now, as soon as it goes on. No other process runs meanwhile. The semaphore stands for one that has not entered yet."

	(owner isNil or: [ owner == released ]) ifFalse: [ owner signalException: anException ]
]
