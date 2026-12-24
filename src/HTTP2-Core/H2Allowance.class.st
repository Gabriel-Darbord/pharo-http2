"
I count what the other side may do now and then, but not all the time, such as opening a stream and dropping it at once. Each time takes one from me, and I fill up again with the time.

	| allowance |
	allowance := H2Allowance size: 1000 perSecond: 100.
	allowance spend

answers true, or false when it is used up.
"
Class {
	#name : 'H2Allowance',
	#superclass : 'Object',
	#instVars : [
		'size',
		'perSecond',
		'available',
		'countedAt'
	],
	#category : 'HTTP2-Core-Support',
	#package : 'HTTP2-Core',
	#tag : 'Support'
}

{ #category : 'instance creation' }
H2Allowance class >> size: anInteger perSecond: aNumber [

	^ self basicNew initializeSize: anInteger perSecond: aNumber
]

{ #category : 'private' }
H2Allowance >> fillUp [
	
	| now |
	now := Time millisecondClockValue.
	available := available + ((Time milliseconds: now since: countedAt) * perSecond / 1000.0) min: size.
	countedAt := now
]

{ #category : 'initialization' }
H2Allowance >> initializeSize: anInteger perSecond: aNumber [

	self initialize.
	size := anInteger.
	perSecond := aNumber.
	available := anInteger.
	countedAt := Time millisecondClockValue
]

{ #category : 'operations' }
H2Allowance >> spend [
	"Takes one. Answers false when there is none."

	available < 1 ifTrue: [ self fillUp ].
	available < 1 ifTrue: [ ^ false ].
	available := available - 1.
	^ true
]
