"
I show an H2Connection: what is known about it, its open streams, and its last frames, the newest first. Select streams to see only their frames.

	client := H2Client to: 'https://example.com'.
	client get: '/'.
	(H2ConnectionPresenter on: client connection) open

The inspector shows me too, for a client, a connection, a server and one of its connections:

	client inspect

What I show stands still until somebody presses Refresh. I show no header and no body.
"
Class {
	#name : 'H2ConnectionPresenter',
	#superclass : 'SpPresenterWithModel',
	#instVars : [
		'summaryTable',
		'streamTable',
		'frameTable',
		'refreshButton'
	],
	#category : 'HTTP2-Tools',
	#package : 'HTTP2-Tools'
}

{ #category : 'model' }
H2ConnectionPresenter >> connection [

	^ self model
]

{ #category : 'layout' }
H2ConnectionPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  add: (SpBoxLayout newLeftToRight
				   addLast: refreshButton expand: false;
				   yourself)
		  expand: false;
		  add: (SpPanedLayout newTopToBottom
				   add: summaryTable;
				   add: (SpPanedLayout newTopToBottom
						    add: streamTable;
						    add: frameTable;
						    yourself);
				   yourself);
		  yourself
]

{ #category : 'accessing' }
H2ConnectionPresenter >> frameTable [

	^ frameTable
]

{ #category : 'initialization' }
H2ConnectionPresenter >> initializePresenters [

	refreshButton := self newButton
		                 label: 'Refresh';
		                 icon: (self iconNamed: #smallUpdate);
		                 action: [ self refresh ];
		                 yourself.
	summaryTable := self newSummaryTable.
	streamTable := self newStreamTable.
	frameTable := self newFrameTable
]

{ #category : 'initialization' }
H2ConnectionPresenter >> initializeWindow: aWindowPresenter [

	super initializeWindow: aWindowPresenter.
	aWindowPresenter
		title: 'HTTP/2 connection';
		initialExtent: 800 @ 600
]

{ #category : 'initialization' }
H2ConnectionPresenter >> modelChanged [

	self refresh
]

{ #category : 'initialization' }
H2ConnectionPresenter >> newFrameTable [

	^ self newTable
		  addColumn: (SpStringTableColumn title: 'Time' evaluated: [ :record | record time asTime print24 ]);
		  addColumn: (SpStringTableColumn title: 'Direction' evaluated: #directionName);
		  addColumn: (SpStringTableColumn title: 'Frame' evaluated: #typeName);
		  addColumn: (SpStringTableColumn title: 'Stream' evaluated: #streamId);
		  addColumn: (SpStringTableColumn title: 'Bytes' evaluated: #size);
		  addColumn: (SpStringTableColumn title: 'More' evaluated: #moreText);
		  beResizable;
		  whenActivatedDo: [ :selection | selection selectedItem inspect ];
		  yourself
]

{ #category : 'initialization' }
H2ConnectionPresenter >> newStreamTable [

	^ self newTable
		  addColumn: (SpStringTableColumn title: 'Stream' evaluated: #id);
		  addColumn: (SpStringTableColumn title: 'State' evaluated: #stateName);
		  addColumn: (SpStringTableColumn title: 'Age (ms)' evaluated: #milliseconds);
		  addColumn: (SpStringTableColumn title: 'Received' evaluated: #receivedSize);
		  addColumn: (SpStringTableColumn title: 'Not read' evaluated: #unreadSize);
		  addColumn: (SpStringTableColumn title: 'Not sent' evaluated: #unsentSize);
		  addColumn: (SpStringTableColumn title: 'Send window' evaluated: #sendWindow);
		  addColumn: (SpStringTableColumn title: 'Receive window' evaluated: #receiveWindow);
		  beResizable;
		  beMultipleSelection;
		  whenSelectionChangedDo: [ :selection | self showFramesOf: selection selectedItems ];
		  whenActivatedDo: [ :selection | selection selectedItem inspect ];
		  yourself
]

{ #category : 'initialization' }
H2ConnectionPresenter >> newSummaryTable [

	^ self newTable
		  hideColumnHeaders;
		  addColumn: ((SpStringTableColumn evaluated: #key)
				   width: 160;
				   yourself);
		  addColumn: (SpStringTableColumn evaluated: #value);
		  yourself
]

{ #category : 'updating' }
H2ConnectionPresenter >> refresh [

	summaryTable items: self connection summary.
	streamTable items: self connection streams.
	self showFramesOf: #(  )
]

{ #category : 'updating' }
H2ConnectionPresenter >> showFramesOf: streams [
	"Without streams, all frames."

	| records ids |
	records := self connection recentFrames reversed.
	ids := streams collect: [ :each | each id ].
	frameTable items: (ids ifEmpty: [ records ] ifNotEmpty: [ records select: [ :each | ids includes: each streamId ] ])
]

{ #category : 'accessing' }
H2ConnectionPresenter >> streamTable [

	^ streamTable
]

{ #category : 'accessing' }
H2ConnectionPresenter >> summaryTable [

	^ summaryTable
]
