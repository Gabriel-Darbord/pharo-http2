"
I let processes wait until something that a lock protects has changed.

	| lock queue condition |
	lock := H2Lock new.
	queue := OrderedCollection new.
	condition := H2Condition on: lock.
	[ lock critical: [ queue add: 1. condition signalAll ] ] fork.
	condition when: [ queue isNotEmpty ] do: [ queue removeFirst ] within: 1000 ifTimedOut: [ nil ]

A process that waits holds nothing, so it can be terminated, or stopped by a time limit, at any moment. Monitor does not allow that: it leaves its lock a second time, and then lets two processes in.
"
Class {
	#name : 'H2Condition',
	#superclass : 'Object',
	#instVars : [
		'lock',
		'changed',
		'waiting'
	],
	#category : 'HTTP2-Core-Support',
	#package : 'HTTP2-Core',
	#tag : 'Support'
}

{ #category : 'instance creation' }
H2Condition class >> on: aLock [

	^ self basicNew initializeLock: aLock
]

{ #category : 'initialization' }
H2Condition >> initializeLock: aLock [

	self initialize.
	lock := aLock.
	changed := Semaphore new.
	waiting := 0
]

{ #category : 'signaling' }
H2Condition >> signalAll [
	"Wakes all who wait, so that they look again. A change that comes just before one of them waits is not lost: it finds its semaphore already signaled. Send me with the lock held."

	| previous |
	waiting = 0 ifTrue: [ ^ self ].
	previous := changed.
	changed := Semaphore new.
	waiting timesRepeat: [ previous signal ].
	waiting := 0
]

{ #category : 'waiting' }
H2Condition >> when: conditionBlock do: aBlock within: millisecondsOrNil ifTimedOut: timeoutBlock [
	"Waits until the condition holds, then runs the block before anything can change it. Runs the other block, outside of the lock, when that takes too long. nil sets no limit. Do not send me with the lock held: nobody could change anything."

	| start change remaining |
	start := Time millisecondClockValue.
	[
		lock critical: [
				conditionBlock value ifTrue: [ ^ aBlock value ].
				waiting := waiting + 1.
				change := changed ].
		millisecondsOrNil ifNil: [ change wait ] ifNotNil: [
				remaining := millisecondsOrNil - (Time millisecondsSince: start).
				remaining > 0 ifFalse: [ ^ timeoutBlock value ].
				change waitTimeoutMilliseconds: remaining ] ] repeat
]
