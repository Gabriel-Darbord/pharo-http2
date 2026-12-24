"
I say that the headers of a block are larger than the decoder accepts. The decoder has read the block to its end, so its table is right and it can read the next block.

	| decoder block |
	block := HPACKEncoder new encode: { HPACKHeader name: 'x-large' value: (String new: 200 withAll: $a) }.
	decoder := HPACKDecoder new maximumListSize: 100.
	[ decoder decode: block ]
		on: HPACKListTooLarge
		do: [ :error | error messageText ]
"
Class {
	#name : 'HPACKListTooLarge',
	#superclass : 'HPACKError',
	#category : 'HTTP2-HPACK',
	#package : 'HTTP2-HPACK'
}
