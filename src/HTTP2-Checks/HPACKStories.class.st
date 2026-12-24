"
I run the cases of hpack-test-case (https://github.com/http2jp/hpack-test-case), header blocks written by several other programs. checks/run.sh downloads them and runs me.

	(HPACKStories in: '/tmp/hpack-test-case' asFileReference) checkDecoder

Each file is a story: the blocks of one connection, which have to be read in their order.

#writeEncodedTo: writes the same headers with HPACKEncoder, for another program to read.
"
Class {
	#name : 'HPACKStories',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'caseCount',
		'failures'
	],
	#category : 'HTTP2-Checks-HPACK',
	#package : 'HTTP2-Checks',
	#tag : 'HPACK'
}

{ #category : 'instance creation' }
HPACKStories class >> in: aFileReference [

	^ self new directory: aFileReference
]

{ #category : 'private' }
HPACKStories >> addFailure: aDictionary of: aFileReference [

	failures add: ('{1}/{2}, case {3}' format: {
				 aFileReference parent basename.
				 aFileReference basename.
				 (aDictionary at: 'seqno') })
]

{ #category : 'accessing' }
HPACKStories >> caseCount [

	^ caseCount
]

{ #category : 'private' }
HPACKStories >> casesOf: aFileReference [

	^ (aFileReference readStreamDo: [ :stream | STONJSON fromStream: stream ]) at: 'cases'
]

{ #category : 'private' }
HPACKStories >> changeTableSizeOf: anEncoder in: aDictionary to: anInteger [

	anEncoder maximumTableSize: anInteger.
	aDictionary at: 'header_table_size' put: anInteger
]

{ #category : 'running' }
HPACKStories >> checkDecoder [
	"Read the blocks of every program and compare their headers. Answers how many there were, or signals an Error when one gave other headers."

	self writers do: [ :writer | self storiesOf: writer do: [ :file | self checkStory: file ] ].
	(caseCount > 0 and: [ failures isEmpty ]) ifFalse: [
			self error: ('{1} of {2} cases failed, the first ones are {3}' format: {
						 failures size.
						 caseCount.
						 (', ' join: (failures first: (10 min: failures size))) }) ].
	^ '{1} cases of {2} programs, 0 failures' format: {
			  caseCount.
			  self writers size }
]

{ #category : 'private' }
HPACKStories >> checkStory: aFileReference [
	"A case without a table size, or with null, keeps the one before."

	| decoder |
	decoder := HPACKDecoder new.
	(self casesOf: aFileReference) do: [ :each |
			caseCount := caseCount + 1.
			(each at: 'header_table_size' ifAbsent: [ nil ]) ifNotNil: [ :size | decoder maximumTableSize: size ].
			(self isRight: each for: decoder) ifFalse: [ self addFailure: each of: aFileReference ] ]
]

{ #category : 'accessing' }
HPACKStories >> directory: aFileReference [

	directory := aFileReference
]

{ #category : 'private' }
HPACKStories >> encodeStory: aFileReference to: otherFileReference [

	| encoder cases |
	encoder := HPACKEncoder new.
	cases := self casesOf: aFileReference.
	cases withIndexDo: [ :each :index |
			caseCount := caseCount + 1.
			index \\ 10 = 0 ifTrue: [ self changeTableSizeOf: encoder in: each to: index * 97 \\ 4097 ].
			each
				at: 'wire'
				put: (encoder encode: ((self headersOf: each) collect: [ :header | HPACKHeader name: header key value: header value ])) hex ].
	otherFileReference
		ensureDelete;
		writeStreamDo: [ :stream | STONJSON put: { ('cases' -> cases) } asDictionary onStream: stream ]
]

{ #category : 'accessing' }
HPACKStories >> failures [
	"A text for each case that gave other headers, or an error."

	^ failures
]

{ #category : 'private' }
HPACKStories >> headersOf: aDictionary [

	^ (aDictionary at: 'headers') collect: [ :each | each associations first ]
]

{ #category : 'initialization' }
HPACKStories >> initialize [

	super initialize.
	caseCount := 0.
	failures := OrderedCollection new
]

{ #category : 'private' }
HPACKStories >> isRight: aDictionary for: aDecoder [

	^ [
		  ((aDecoder decode: (ByteArray readHexFrom: (aDictionary at: 'wire'))) collect: [ :each | each asAssociation ])
		  = (self headersOf: aDictionary) ]
		  on: HPACKError
		  do: [ false ]
]

{ #category : 'private' }
HPACKStories >> storiesOf: aFileReference do: aBlock [

	(self storyFilesOf: aFileReference) do: aBlock
]

{ #category : 'private' }
HPACKStories >> storyFilesOf: aFileReference [

	^ (aFileReference filesMatching: 'story_*.json') sorted: #basename ascending
]

{ #category : 'running' }
HPACKStories >> writeEncodedTo: aFileReference [
	"For each story of raw-data: a file with the same cases, and the bytes of HPACKEncoder as their wire. The table changes its size now and then."

	aFileReference ensureCreateDirectory.
	self storiesOf: directory / 'raw-data' do: [ :file | self encodeStory: file to: aFileReference / file basename ].
	^ caseCount
]

{ #category : 'private' }
HPACKStories >> writers [
	"Every folder with stories in it, except raw-data, which has headers only."

	^ directory directories select: [ :each | each basename ~= 'raw-data' and: [ (self storyFilesOf: each) isNotEmpty ] ]
]
