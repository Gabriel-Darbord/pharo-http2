"
I test the small objects that a connection is made of: the lock, the condition, the queue, the settings and the allowance.
"
Class {
	#name : 'H2SupportTest',
	#superclass : 'TestCase',
	#category : 'HTTP2-Tests-Core',
	#package : 'HTTP2-Tests',
	#tag : 'Core'
}

{ #category : 'tests' }
H2SupportTest >> testAllowance [

	| allowance |
	allowance := H2Allowance size: 3 perSecond: 100.
	3 timesRepeat: [ self assert: allowance spend ].
	self deny: allowance spend.
	(Delay forMilliseconds: 30) wait.
	self assert: allowance spend
]

{ #category : 'tests' }
H2SupportTest >> testClosedStreamsForgetTheOldest [

	| closed |
	closed := H2ClosedStreams new.
	closed remember: 1 window: 10.
	self assert: (closed isIgnored: 1).
	self deny: (closed isIgnored: 3).
	3 to: closed capacity * 2 + 1 by: 2 do: [ :each | closed remember: each ].
	self deny: (closed includes: 1).
	self assert: (closed includes: 3).
	self deny: (closed isIgnored: 3)
]

{ #category : 'tests' }
H2SupportTest >> testClosedStreamsKeepTheirWindows [

	| closed |
	closed := H2ClosedStreams new.
	closed
		remember: 1;
		remember: 3 window: 10.
	self assert: (closed take: 10 from: 3).
	self deny: (closed take: 1 from: 3).
	closed growWindows: 5.
	self assert: (closed take: 4 from: 3).
	self deny: (closed isIgnored: 1)
]

{ #category : 'tests' }
H2SupportTest >> testCondition [

	| lock condition isReady |
	lock := H2Lock new.
	condition := H2Condition on: lock.
	isReady := false.
	[
		(Delay forMilliseconds: 20) wait.
		lock critical: [
				isReady := true.
				condition signalAll ] ] fork.
	self
		assert: (condition
				 when: [ isReady ]
				 do: [ 1 ]
				 within: 2000
				 ifTimedOut: [ 2 ])
		equals: 1.
	self
		assert: (condition
				 when: [ false ]
				 do: [ 1 ]
				 within: 20
				 ifTimedOut: [ 2 ])
		equals: 2
]

{ #category : 'tests' }
H2SupportTest >> testErrorCodes [

	self assert: (H2ErrorCode nameOf: H2ErrorCode http11Required) equals: 'HTTP_1_1_REQUIRED'.
	self assert: (H2ErrorCode nameOf: 1234) equals: '1234'
]

{ #category : 'tests' }
H2SupportTest >> testLockAfterATerminatedProcess [

	| lock holder waiting done |
	lock := H2Lock new.
	done := Semaphore new.
	holder := [ lock critical: [ (Delay forSeconds: 5) wait ] ] forkAt: Processor activePriority + 1.
	waiting := [ lock critical: [ done signal ] ] forkAt: Processor activePriority + 1.
	holder terminate.
	self deny: (done waitTimeoutSeconds: 2).
	waiting terminate
]

{ #category : 'tests' }
H2SupportTest >> testLockAfterAWaitThatWasStopped [

	| lock gate |
	lock := H2Lock new.
	gate := Semaphore new.
	[ lock critical: [ gate wait ] ] forkAt: Processor activePriority + 1.
	self assert: ([ lock critical: [ 1 ] ] valueWithin: 20 milliSeconds onTimeout: [ 2 ]) equals: 2.
	gate signal.
	self assert: (lock critical: [ 3 ]) equals: 3
]

{ #category : 'tests' }
H2SupportTest >> testLockCanBeEnteredAgain [

	| lock |
	lock := H2Lock new.
	self assert: (lock critical: [ lock critical: [ 7 ] ]) equals: 7.
	self deny: lock isHeldByActiveProcess
]

{ #category : 'tests' }
H2SupportTest >> testLockLetsOneProcessIn [

	| lock inside most done |
	lock := H2Lock new.
	inside := most := 0.
	done := Semaphore new.
	10 timesRepeat: [
			[
				50 timesRepeat: [
						lock critical: [
								inside := inside + 1.
								most := most max: inside.
								Processor yield.
								inside := inside - 1 ] ].
				done signal ] fork ].
	10 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: most equals: 1
]

{ #category : 'tests' }
H2SupportTest >> testQueueKeepsTheOrder [

	| queue written read random bytes |
	queue := H2ByteQueue new.
	random := Random seed: 42.
	written := read := 0.
	1000 timesRepeat: [
			| count |
			count := random nextInteger: 300.
			queue nextPutAll: ((1 to: count) collect: [ :each | written + each \\ 251 ] as: ByteArray) startingAt: 1 count: count.
			written := written + count.
			count := queue size min: (random nextInteger: 320).
			bytes := ByteArray new: count.
			queue next: count into: bytes startingAt: 1.
			self assert: bytes equals: ((1 to: count) collect: [ :each | read + each \\ 251 ] as: ByteArray).
			read := read + count.
			self assert: queue size equals: written - read ]
]

{ #category : 'tests' }
H2SupportTest >> testSettings [

	| settings |
	settings := H2Settings new.
	self assert: settings initialWindowSize equals: 65535.
	self assert: settings maximumStreams isNil.
	settings at: 99 put: 1.
	settings at: H2Settings maximumStreams put: 7.
	self assert: settings maximumStreams equals: 7.
	self should: [ settings at: H2Settings enablePush put: 2 ] raise: H2ConnectionError.
	self should: [ settings at: H2Settings maximumFrameSize put: 100 ] raise: H2ConnectionError.
	self should: [ settings at: H2Settings initialWindowSize put: 16r80000000 ] raise: H2ConnectionError
]
