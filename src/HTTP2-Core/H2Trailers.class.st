"
I am the headers that come after a body (RFC 9113, 8.1). I have no pseudo-headers.

	H2Trailers from: { HPACKHeader name: 'x-checksum' value: '90150983' }
"
Class {
	#name : 'H2Trailers',
	#superclass : 'H2HeaderList',
	#category : 'HTTP2-Core-Messages',
	#package : 'HTTP2-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
H2Trailers class >> pseudoHeaderNames [

	^ #(  )
]
