Extension { #name : 'ZnEntity' }

{ #category : '*HTTP2-Core' }
ZnEntity >> isHeldInMemory [
	"Whether I can be written more than once, and nobody waits for my bytes. A body that comes from a file, from another program or from a block says no, and so does one that nobody knows."

	^ false
]
