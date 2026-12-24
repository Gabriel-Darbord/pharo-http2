"
I say what my sender allows or wants (RFC 9113, 6.5). My entries are associations of the number of a setting with its value, see H2Settings. The other side confirms me with an empty frame of the same type.

	H2SettingsFrame entries: { H2Settings maximumStreams -> 100 }.
	H2SettingsFrame acknowledgment
"
Class {
	#name : 'H2SettingsFrame',
	#superclass : 'H2Frame',
	#instVars : [
		'entries'
	],
	#category : 'HTTP2-Core-Frames',
	#package : 'HTTP2-Core',
	#tag : 'Frames'
}

{ #category : 'instance creation' }
H2SettingsFrame class >> acknowledgment [

	^ self new
		  flags: 1;
		  yourself
]

{ #category : 'instance creation' }
H2SettingsFrame class >> entries: associations [

	^ self new
		  entries: associations;
		  yourself
]

{ #category : 'accessing' }
H2SettingsFrame class >> typeCode [

	^ 4
]

{ #category : 'accessing' }
H2SettingsFrame class >> typeName [

	^ 'SETTINGS'
]

{ #category : 'reading' }
H2SettingsFrame >> checkStreamId [

	self checkNoStreamId
]

{ #category : 'accessing' }
H2SettingsFrame >> detail [

	self isAcknowledgment ifTrue: [ ^ 'acknowledgment' ].
	^ String streamContents: [ :stream |
		  entries do: [ :each | stream << (H2Settings nameOf: each key) << '=' << each value asString ] separatedBy: [ stream space ] ]
]

{ #category : 'accessing' }
H2SettingsFrame >> entries [

	^ entries
]

{ #category : 'accessing' }
H2SettingsFrame >> entries: associations [

	entries := associations
]

{ #category : 'initialization' }
H2SettingsFrame >> initialize [

	super initialize.
	entries := #(  )
]

{ #category : 'testing' }
H2SettingsFrame >> isAcknowledgment [

	^ self hasFlag: 1
]

{ #category : 'testing' }
H2SettingsFrame >> isSettings [

	^ true
]

{ #category : 'accessing' }
H2SettingsFrame >> payloadSize [

	^ entries size * 6
]

{ #category : 'reading' }
H2SettingsFrame >> readPayload: aByteArray [

	self isAcknowledgment ifTrue: [ ^ self checkSizeOf: aByteArray is: 0 ].
	aByteArray size \\ 6 = 0 ifFalse: [ H2ConnectionError frameSizeError: 'SETTINGS has a wrong size' ].
	entries := (1 to: aByteArray size by: 6) collect: [ :index |
		           (self uint16At: index in: aByteArray) -> (self uint32At: index + 2 in: aByteArray) ]
]

{ #category : 'dispatching' }
H2SettingsFrame >> receivedBy: aConnection [

	self isAcknowledgment
		ifTrue: [ aConnection receiveSettingsAcknowledgment ]
		ifFalse: [ aConnection receiveSettings: self ]
]

{ #category : 'writing' }
H2SettingsFrame >> writePayloadOn: aBuffer [

	entries do: [ :each |
			aBuffer
				uint16: each key;
				uint32: each value ]
]
