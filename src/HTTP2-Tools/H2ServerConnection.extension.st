Extension { #name : 'H2ServerConnection' }

{ #category : '*HTTP2-Tools' }
H2ServerConnection >> summary [

	^ super summary
		  add: 'Running handlers' -> self runningCount asString;
		  yourself
]
