Extension { #name : 'H2Client' }

{ #category : '*HTTP2-Tools' }
H2Client >> inspectionConnection: aBuilder [

	<inspectorPresentationOrder: 0 title: 'HTTP/2'>
	^ aBuilder instantiate: H2ConnectionPresenter on: self connection
]

{ #category : '*HTTP2-Tools' }
H2Client >> inspectionConnectionContext: aContext [
	"Before the first request there is no connection to show."

	aContext active: self connection isNotNil
]
