Extension { #name : 'H2TransportError' }

{ #category : '*HTTP2-Core' }
H2TransportError >> endConnection: aConnection [

	aConnection breakWith: messageText
]
