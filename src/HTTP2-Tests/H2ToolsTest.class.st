"
I test what the inspector shows of clients, servers and connections.
"
Class {
	#name : 'H2ToolsTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'HTTP2-Tests-Tools',
	#package : 'HTTP2-Tests',
	#tag : 'Tools'
}

{ #category : 'helpers' }
H2ToolsTest >> paneOf: anObject [
	"The inspector finds it by its pragma. The message that it sends to build a pane has another name in Pharo 12."

	^ (StInspectionCollector on: anObject) collectInspectionContexts
		  detect: [ :each | each title = 'HTTP/2' ]
		  ifFound: [ :context | anObject perform: context methodSelector with: context newPresenterBuilder ]
		  ifNone: [ nil ]
]

{ #category : 'running' }
H2ToolsTest >> setUp [

	super setUp.
	server := H2Server on: 0.
	server
		bindingAddress: NetNameResolver loopBackAddress;
		onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'Hello') ];
		start.
	client := H2Client to: server localUrl
]

{ #category : 'running' }
H2ToolsTest >> tearDown [

	client closeNow.
	client connection ifNotNil: [ :connection | connection waitUntilOver: 3000 ].
	server stopNow.
	super tearDown
]

{ #category : 'tests' }
H2ToolsTest >> testClientWithoutConnection [

	self assert: (self paneOf: client) isNil.
	client get: '/'.
	self assert: (self paneOf: client) connection identicalTo: client connection
]

{ #category : 'tests' }
H2ToolsTest >> testClosedConnection [

	| pane |
	client get: '/'.
	client closeNow.
	client connection waitUntilOver: 3000.
	pane := self paneOf: client.
	self assert: (pane summaryTable items detect: [ :each | each key = 'State' ]) value equals: 'closed'
]

{ #category : 'tests' }
H2ToolsTest >> testConnection [

	| pane frames |
	client get: '/one'.
	client get: '/two'.
	pane := self paneOf: client connection.
	self assert: (pane summaryTable items detect: [ :each | each key = 'State' ]) value equals: 'open'.
	self assertEmpty: pane streamTable items.
	frames := pane frameTable items.
	self assert: frames last typeName equals: 'SETTINGS'.
	self assert: (frames count: [ :each | each typeName = 'HEADERS' and: [ each isSent ] ]) equals: 2.
	frames do: [ :each | self deny: (each printString includesSubstring: '/one') ]
]

{ #category : 'tests' }
H2ToolsTest >> testFramesOfSelectedStreams [

	| pane stop first second |
	stop := Semaphore new.
	server onRequest: [ :request |
			stop wait.
			ZnResponse ok: (ZnEntity text: 'Hello') ].
	first := client getAsync: '/'.
	second := client getAsync: '/'.
	(Delay forMilliseconds: 200) wait.
	pane := self paneOf: client.
	self assert: (pane streamTable items collect: [ :each | each id ] as: Array) equals: #( 1 3 ).
	pane streamTable selectIndex: 2.
	self assert: (pane frameTable items collect: [ :each | each streamId ] as: Set) equals: #( 3 ) asSet.
	pane streamTable unselectAll.
	self assert: (pane frameTable items anySatisfy: [ :each | each streamId = 1 ]).
	2 timesRepeat: [ stop signal ].
	first value.
	second value.
	pane refresh.
	self assertEmpty: pane streamTable items
]

{ #category : 'tests' }
H2ToolsTest >> testServer [

	self assertEmpty: (self paneOf: server) items.
	client get: '/'.
	self assert: (self paneOf: server) items size equals: 1.
	self assert: (self paneOf: server connections anyOne) connection identicalTo: server connections anyOne
]
