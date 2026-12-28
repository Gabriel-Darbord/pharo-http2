"
I measure what this image holds.

	H2CheckMemory used. ""bytes""
	H2CheckMemory processCount ""the processes of HTTP/2 connections""
"
Class {
	#name : 'H2CheckMemory',
	#superclass : 'Object',
	#category : 'HTTP2-Checks-Server',
	#package : 'HTTP2-Checks',
	#tag : 'Server'
}

{ #category : 'measuring' }
H2CheckMemory class >> processCount [

	^ Process allSubInstances count: [ :each | (each name beginsWith: 'HTTP/2') and: [ each isTerminated not ] ]
]

{ #category : 'measuring' }
H2CheckMemory class >> used [
	"The bytes of the objects that are still needed. No other process may run in between, for what it throws away would count too."

	^ [
		  Smalltalk garbageCollect.
		  Smalltalk vm memorySize - Smalltalk vm freeSize ] valueUnpreemptively
]
