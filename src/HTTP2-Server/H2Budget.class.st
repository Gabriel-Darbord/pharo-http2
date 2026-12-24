"
I count the bytes that the requests of a server, or of one connection, hold together. Who wants to keep bytes takes them from me first, and gives them back later.

	budget := H2Budget new.
	budget take: 80 within: 100. ""true""
	budget take: 30 within: 100. ""false, and nothing is taken""
	budget giveBack: 80.
	budget used ""0""
"
Class {
	#name : 'H2Budget',
	#superclass : 'Object',
	#instVars : [
		'used',
		'lock'
	],
	#category : 'HTTP2-Server',
	#package : 'HTTP2-Server'
}

{ #category : 'taking' }
H2Budget >> giveBack: count [

	lock critical: [ used := used - count ]
]

{ #category : 'testing' }
H2Budget >> hasRoomFor: count within: total [

	^ used + count <= total
]

{ #category : 'initialization' }
H2Budget >> initialize [

	super initialize.
	used := 0.
	lock := H2Lock new
]

{ #category : 'taking' }
H2Budget >> take: count within: total [
	"Answers whether there were so many left."

	^ lock critical: [
			  | isEnough |
			  isEnough := used + count <= total.
			  isEnough ifTrue: [ used := used + count ].
			  isEnough ]
]

{ #category : 'accessing' }
H2Budget >> used [

	^ used
]
