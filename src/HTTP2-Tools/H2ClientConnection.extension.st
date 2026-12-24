Extension { #name : 'H2ClientConnection' }

{ #category : '*HTTP2-Tools' }
H2ClientConnection >> summary [

	^ super summary
		  add: 'Waiting for a stream' -> self waitingCount asString;
		  add: 'Answers' -> answeredCount asString;
		  yourself
]
