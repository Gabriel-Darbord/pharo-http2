Extension { #name : 'H2NotSupported' }

{ #category : '*HTTP2-Core' }
H2NotSupported >> endConnection: aConnection [
	"The server would not understand a GOAWAY."

	aConnection breakBecause: (H2StreamEnded unprocessedCode: code text: messageText)
]
