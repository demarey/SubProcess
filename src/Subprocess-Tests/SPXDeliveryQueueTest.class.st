"
I test the delivery of callbacks in a Pharo Process of their own.
"
Class {
	#name : 'SPXDeliveryQueueTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXDeliveryQueueTest >> testDeliveriesGoOnAfterTheirProcessWasTerminated [
	"Somebody may terminate it from a process browser or a debugger, and Pharo's test runner terminates the processes a test forked"

	| queue started delivered |
	queue := SPXDeliveryQueue new.
	started := Semaphore new.
	delivered := Semaphore new.
	queue schedule: [
		started signal.
		Semaphore new wait ].
	self deny: (started waitTimeoutMilliseconds: 1000).
	(queue instVarNamed: #process) terminate.
	queue schedule: [ delivered signal ].
	self deny: (delivered waitTimeoutMilliseconds: 1000)
]
