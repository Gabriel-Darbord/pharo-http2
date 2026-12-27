"
I say since when somebody waits for the other side to do enough.

	progress := H2Progress new.
	progress least: 1000.
	progress add: 600.
	progress add: 600.
	progress at

The other side is a stranger. If each byte began the time again, one byte now and then would hold a connection and its memory for ever. So the time begins again once there were #least bytes since the last time.

- at: when that was, on the clock of milliseconds;
- count: the bytes since then;
- least: how many are enough, 1 at first.
"
Class {
	#name : 'H2Progress',
	#superclass : 'Object',
	#instVars : [
		'at',
		'count',
		'least'
	],
	#category : 'HTTP2-Transport-Support',
	#package : 'HTTP2-Transport',
	#tag : 'Support'
}

{ #category : 'counting' }
H2Progress >> add: anInteger [

	count := count + anInteger.
	count >= least ifTrue: [ self restart ]
]

{ #category : 'accessing' }
H2Progress >> at [

	^ at
]

{ #category : 'initialization' }
H2Progress >> initialize [

	super initialize.
	least := 1.
	self restart
]

{ #category : 'accessing' }
H2Progress >> least: anInteger [

	least := anInteger
]

{ #category : 'counting' }
H2Progress >> restart [
	"Somebody begins to wait now, or nothing is left to wait for."

	count := 0.
	at := Time millisecondClockValue
]
