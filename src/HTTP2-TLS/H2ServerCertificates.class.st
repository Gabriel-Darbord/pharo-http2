"
I give each new connection of a server the certificate of today. A server has one of me while it runs with TLS.

	certificates := H2ServerCertificates settings: anH2ServerTLSSettings.
	certificates context. ""for the next connection""
	certificates look ""every second""

look finds out whether a file is another one, and then opens a new H2ServerTLSContext. The connections that are open keep the one that they have.

- A file can be found half written, or the new certificate can be there before its key. So look only takes what has stayed the same between two looks.
- When the new files cannot be used, I keep what I have and signal the error, once for each state of the files. I try again at each look.
- After a day I open a new context even when nothing has changed. The key that protects the tickets of the clients is then a new one.

What a message changes in the settings counts for the next connection. When it cannot be used, look tells it.

I come from grpc-pharo (GRPCServerCertificates at de98faf).
"
Class {
	#name : 'H2ServerCertificates',
	#superclass : 'Object',
	#instVars : [
		'settings',
		'context',
		'openedAt',
		'changeCount',
		'seenStamps',
		'reportedStamps',
		'lock'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'constants' }
H2ServerCertificates class >> maximumAge [
	"How many milliseconds a context serves new connections"

	^ 24 * 60 * 60 * 1000
]

{ #category : 'instance creation' }
H2ServerCertificates class >> settings: anH2ServerTLSSettings [
	"Signals H2TLSError when the settings cannot be used."

	^ self new setSettings: anH2ServerTLSSettings
]

{ #category : 'accessing' }
H2ServerCertificates >> context [
	"The H2ServerTLSContext for the next connection."

	^ lock critical: [
			  (changeCount = settings changeCount and: [ context isFree not ]) ifFalse: [ self takeChange ].
			  context ]
]

{ #category : 'initialization' }
H2ServerCertificates >> initialize [

	super initialize.
	lock := H2Lock new
]

{ #category : 'private' }
H2ServerCertificates >> isCurrent: stamps [

	^ openedAt isNotNil and: [ (context isUsableWith: stamps) and: [ (Time millisecondsSince: openedAt) < self class maximumAge ] ]
]

{ #category : 'renewing' }
H2ServerCertificates >> look [
	"Signals an error only when nobody knows it yet."

	lock critical: [
			| stamps haveSettled |
			stamps := settings fileStamps.
			haveSettled := stamps = seenStamps.
			seenStamps := stamps.
			(haveSettled and: [ (self isCurrent: stamps) not ]) ifTrue: [ self reloadReporting: stamps ] ]
]

{ #category : 'renewing' }
H2ServerCertificates >> reload [
	"Reads everything now. Signals H2TLSError when it cannot be used, and keeps what I have."

	lock critical: [
			| count |
			count := settings changeCount.
			context := settings openContext.
			changeCount := count.
			openedAt := Time millisecondClockValue.
			reportedStamps := nil ]
]

{ #category : 'private' }
H2ServerCertificates >> reloadReporting: stamps [

	[ self reload ]
		on: Error
		do: [ :error |
				stamps = reportedStamps ifFalse: [
						reportedStamps := stamps.
						error pass ] ]
]

{ #category : 'initialization' }
H2ServerCertificates >> setSettings: anH2ServerTLSSettings [

	settings := anH2ServerTLSSettings.
	self reload
]

{ #category : 'private' }
H2ServerCertificates >> takeChange [
	"A client must not suffer from settings that cannot be used. Without a time, I am not current, so the next look tries again and tells the error."

	[ self reload ]
		on: H2TLSError
		do: [ :error |
				context isFree ifTrue: [ error pass ].
				changeCount := settings changeCount.
				openedAt := nil ]
]
