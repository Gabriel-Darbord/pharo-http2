Extension { #name : 'H2Connection' }

{ #category : '*HTTP2-Tools' }
H2Connection >> inspectionConnection: aBuilder [

	<inspectorPresentationOrder: 0 title: 'HTTP/2'>
	^ aBuilder instantiate: H2ConnectionPresenter on: self
]

{ #category : '*HTTP2-Tools' }
H2Connection >> summary [
	"What a person wants to know first: associations of a name and a text."

	^ {
		  ('Connection' -> self name).
		  ('State' -> self stateName).
		  ('Reason of the end' -> (failure ifNil: [ '' ] ifNotNil: [ failure description ])).
		  ('Other side' -> (transport peerAddress ifNil: [ '' ])).
		  ('Transport' -> transport description).
		  ('Age' -> (Duration milliSeconds: self milliseconds) humanReadablePrintString).
		  ('Open streams' -> self streams size asString).
		  ('Send window' -> sendWindow asString).
		  ('Receive window' -> receiveWindow asString) } asOrderedCollection
]
