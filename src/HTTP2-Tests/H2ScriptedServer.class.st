"
I stand for an H2Server in the tests of one H2ServerConnection. A block gets each stream.

	H2ScriptedServer handler: [ :stream | stream cancel ]
"
Class {
	#name : 'H2ScriptedServer',
	#superclass : 'Object',
	#instVars : [
		'handler',
		'hasRoom',
		'ended'
	],
	#category : 'HTTP2-Tests-Peers',
	#package : 'HTTP2-Tests',
	#tag : 'Peers'
}

{ #category : 'instance creation' }
H2ScriptedServer class >> handler: aBlock [

	^ self new
		  handler: aBlock;
		  yourself
]

{ #category : 'connections' }
H2ScriptedServer >> connectionIsOver: aConnection [

	ended add: aConnection
]

{ #category : 'accessing' }
H2ScriptedServer >> ended [
	"The connections that are over."

	^ ended
]

{ #category : 'connections' }
H2ScriptedServer >> handleStream: aStream [

	[ handler value: aStream ]
		on: H2StreamEnded
		do: [ ]
]

{ #category : 'accessing' }
H2ScriptedServer >> handler: aBlock [

	handler := aBlock
]

{ #category : 'connections' }
H2ScriptedServer >> handlerPriority [

	^ Processor userInterruptPriority
]

{ #category : 'accessing' }
H2ScriptedServer >> hasRoom: aBoolean [

	hasRoom := aBoolean
]

{ #category : 'connections' }
H2ScriptedServer >> hasRoomForBodies [

	^ hasRoom
]

{ #category : 'initialization' }
H2ScriptedServer >> initialize [

	super initialize.
	hasRoom := true.
	ended := OrderedCollection new
]
