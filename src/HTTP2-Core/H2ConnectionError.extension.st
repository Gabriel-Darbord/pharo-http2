Extension { #name : 'H2ConnectionError' }

{ #category : '*HTTP2-Core' }
H2ConnectionError >> endConnection: aConnection [

	aConnection endWithCode: code text: messageText
]
