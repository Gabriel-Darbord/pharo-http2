"
I stand for an H2Server in the tests of one H2ServerConnection. A block gets each stream.

	H2ScriptedServer handler: [ :stream | stream cancel ]
"
Class {
	#name : 'H2ScriptedServer',
	#superclass : 'Object',
	#instVars : [
		'handler',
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

{ #category : 'initialization' }
H2ScriptedServer >> initialize [

	super initialize.
	ended := OrderedCollection new
]

{ #category : 'connections' }
H2ScriptedServer >> releaseRoomOf: aStream [

	
]

{ #category : 'connections' }
H2ScriptedServer >> reserveMoreRoomFor: aStream [

	
]

{ #category : 'connections' }
H2ScriptedServer >> reserveRoomFor: aStream [

	^ true
]
