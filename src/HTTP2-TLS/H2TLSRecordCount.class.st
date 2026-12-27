"
I count the records of TLS that come from the other side, and how many of them had data. A session has one of me.

	count := H2TLSRecordCount new.
	count add: bytes size: bytes size.
	count noteData.
	count isExcessive

A change of keys is such a record without data. It costs this side more than the other one, and OpenSSL takes as many as come. A program that reads would then work for one connection only, and never come to an end. A good client sends a few in the handshake, and then changes its keys after millions of records.

I read only the start of each record, which is not encrypted: five bytes, and the last two say how many follow.
"
Class {
	#name : 'H2TLSRecordCount',
	#superclass : 'Object',
	#instVars : [
		'headerSize',
		'length',
		'missing',
		'records',
		'dataRecords'
	],
	#category : 'HTTP2-TLS-TLS',
	#package : 'HTTP2-TLS',
	#tag : 'TLS'
}

{ #category : 'constants' }
H2TLSRecordCount class >> maximumWithoutData [
	"The largest handshakes, with a long chain of certificates, have some twenty."

	^ 100
]

{ #category : 'counting' }
H2TLSRecordCount >> add: aByteArray size: size [
	"What the network has brought. A record can end in one piece and its header start in the next."

	| index |
	index := 1.
	[ index <= size ] whileTrue: [
			missing > 0
				ifTrue: [
						| skipped |
						skipped := missing min: size - index + 1.
						missing := missing - skipped.
						index := index + skipped ]
				ifFalse: [
						self addToHeader: (aByteArray at: index).
						index := index + 1 ] ]
]

{ #category : 'private' }
H2TLSRecordCount >> addToHeader: aByte [
	"length holds the last two bytes."

	headerSize := headerSize + 1.
	length := (length bitAnd: 16rFF) * 256 + aByte.
	headerSize < 5 ifTrue: [ ^ self ].
	records := records + 1.
	missing := length.
	headerSize := 0
]

{ #category : 'initialization' }
H2TLSRecordCount >> initialize [

	super initialize.
	headerSize := length := missing := records := dataRecords := 0
]

{ #category : 'testing' }
H2TLSRecordCount >> isExcessive [
	"Ask when all that came is read. A connection can last for months, so its data allows some more."

	^ records - dataRecords > (self class maximumWithoutData + (dataRecords // 1000))
]

{ #category : 'counting' }
H2TLSRecordCount >> noteData [
	"A whole record with data was read."

	dataRecords := dataRecords + 1
]
