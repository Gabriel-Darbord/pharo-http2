"
I play a system that judges certificates, on every platform. I answer what the test wants, and remember what I was asked.

	trust := H2TestSystemTrust answering: [ 'it is distrusted' ].
	trust refusalOf: { certificate } from: 'localhost' within: 1. ""'it is distrusted'""
	trust serverName. ""'localhost'""
"
Class {
	#name : 'H2TestSystemTrust',
	#superclass : 'H2SystemTrust',
	#instVars : [
		'answer',
		'certificates',
		'serverName'
	],
	#category : 'HTTP2-Tests-TLS',
	#package : 'HTTP2-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
H2TestSystemTrust class >> answering: aBlock [
	"The block answers why the certificate is refused, or nil. A library normally has one instance, but each test needs its own."

	^ self basicNew
		  initialize;
		  setAnswer: aBlock;
		  yourself
]

{ #category : 'testing' }
H2TestSystemTrust class >> isOfThisPlatform [

	^ false
]

{ #category : 'accessing' }
H2TestSystemTrust >> certificates [

	^ certificates
]

{ #category : 'private' }
H2TestSystemTrust >> judgementOf: anArray from: aString [

	certificates := anArray.
	serverName := aString.
	^ answer value
]

{ #category : 'accessing' }
H2TestSystemTrust >> serverName [
	"nil when nobody has asked"

	^ serverName
]

{ #category : 'initialization' }
H2TestSystemTrust >> setAnswer: aBlock [

	answer := aBlock
]
