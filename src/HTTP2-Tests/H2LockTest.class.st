"
I check that an H2Lock lets one process in at a time, whatever happens to the others, and that who waits goes first.
"
Class {
	#name : 'H2LockTest',
	#superclass : 'TestCase',
	#instVars : [
		'lock'
	],
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'helpers' }
H2LockTest >> assertIsInOrder [

	| inside most done |
	inside := most := 0.
	done := Semaphore new.
	10 timesRepeat: [
			[
				lock critical: [
						inside := inside + 1.
						most := most max: inside.
						1 milliSecond wait.
						inside := inside - 1 ].
				done signal ] forkAt: Processor activePriority + 1 ].
	10 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: most equals: 1
]

{ #category : 'running' }
H2LockTest >> setUp [

	super setUp.
	lock := H2Lock new
]

{ #category : 'tests' }
H2LockTest >> testIsFreeWhenTheOnlyOneItWokeIsStopped [
	"The first one is awake, but has not run yet, and nobody waits behind it."

	| leave first |
	leave := Semaphore new.
	[ lock critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	first := [ lock critical: [ ] ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	first terminate.
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testLetsNobodyInBeforeTheOneItWoke [
	"The first one is awake, but has not run yet when this process asks too."

	| leave order |
	leave := Semaphore new.
	order := OrderedCollection new.
	[ lock critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	[ lock critical: [ order add: #first ] ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	lock critical: [ order add: #second ].
	self assert: order asArray equals: #( first second )
]

{ #category : 'tests' }
H2LockTest >> testStaysInOrderWhenAWaitingProcessIsStopped [
	"By a time limit or for good, just when its turn comes too."

	| holder |
	20 timesRepeat: [
			| process |
			holder := [ lock critical: [ 2 milliSeconds wait ] ] forkAt: Processor activePriority + 1.
			process := [ lock critical: [ ] ] forkAt: Processor activePriority + 1.
			process terminate.
			[ lock critical: [ ] ] valueWithin: 1 milliSecond onTimeout: [ ].
			process := [ lock critical: [ ] ] forkAt: Processor activePriority - 1.
			2 milliSeconds wait.
			process terminate ].
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testStaysInOrderWhenItsBlockFails [

	self should: [ lock critical: [ H2Error signal ] ] raise: H2Error.
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testStopsNobodyWhenItIsFree [

	lock stopOwnerWith: Error new.
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testStopsNobodyWhileTheOneItWokeHasNotRun [
	"The semaphore is the owner then, and no process."

	| leave hasEntered |
	leave := Semaphore new.
	hasEntered := Semaphore new.
	[ lock critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	[ lock critical: [ hasEntered signal ] ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	lock stopOwnerWith: Error new.
	self deny: (hasEntered waitTimeoutSeconds: 5).
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testStopsTheOwner [

	| failure done |
	done := Semaphore new.
	[
		[ lock critical: [ Semaphore new wait ] ]
			on: H2TLSError
			do: [ :error | failure := error ].
		done signal ] forkAt: Processor activePriority + 1.
	lock stopOwnerWith: H2TLSError imageRestarted.
	self deny: (done waitTimeoutSeconds: 5).
	self assert: failure messageText equals: H2TLSError imageRestarted messageText.
	self assertIsInOrder
]

{ #category : 'tests' }
H2LockTest >> testWakesTheNextWhenTheOneItWokeIsStopped [
	"The first one is awake, but has not run yet."

	| leave first done |
	leave := Semaphore new.
	done := Semaphore new.
	[ lock critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	first := [ lock critical: [ ] ] forkAt: Processor activePriority - 1.
	[
		lock critical: [ ].
		done signal ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	first terminate.
	self deny: (done waitTimeoutSeconds: 5)
]
