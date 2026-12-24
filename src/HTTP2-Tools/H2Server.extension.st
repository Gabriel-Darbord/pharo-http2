Extension { #name : 'H2Server' }

{ #category : '*HTTP2-Tools' }
H2Server >> inspectionConnections: aBuilder [

	<inspectorPresentationOrder: 0 title: 'HTTP/2'>
	^ aBuilder newTable
		  addColumn: (SpStringTableColumn title: 'Connection' evaluated: #name);
		  addColumn: (SpStringTableColumn title: 'State' evaluated: #stateName);
		  addColumn: (SpStringTableColumn title: 'Other side' evaluated: [ :connection | connection transport peerAddress ]);
		  addColumn: (SpStringTableColumn title: 'Streams' evaluated: [ :connection | connection streams size ]);
		  addColumn: (SpStringTableColumn title: 'Age (ms)' evaluated: #milliseconds);
		  items: self connections;
		  beResizable;
		  yourself
]
