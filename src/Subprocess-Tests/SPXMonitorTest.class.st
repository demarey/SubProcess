Class {
	#name : 'SPXMonitorTest',
	#superclass : 'TestCase',
	#instVars : [
		'monitor'
	],
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPXMonitorTest >> setUp [

	super setUp.
	monitor := SPXMonitor new
]

{ #category : 'tests' }
SPXMonitorTest >> testWaitingEndsWhenTheConditionDoes [

	| waiting done |
	waiting := true.
	done := false.
	[
	monitor critical: [ monitor waitWhile: [ waiting ] upTo: 5 seconds ].
	done := true ] forkAt: Processor userInterruptPriority.
	self deny: done.
	monitor critical: [
		waiting := false.
		monitor signalAll ].
	self assert: done
]

{ #category : 'tests' }
SPXMonitorTest >> testWaitingWithADeadlineGivesUp [

	| started |
	started := Time millisecondClockValue.
	monitor critical: [ monitor waitWhile: [ true ] upTo: 30 milliSeconds ].
	self assert: Time millisecondClockValue - started >= 30
]

{ #category : 'tests' }
SPXMonitorTest >> testWaitingWhileEnteredTwiceIsAnError [
	"Waiting gives the monitor up only once. Entered twice, it would stay taken while waiting, and whoever must change the condition could never enter."

	monitor critical: [
		monitor critical: [
			self should: [ monitor waitWhile: [ true ] upTo: 30 milliSeconds ] raise: Error ] ]
]

{ #category : 'tests' }
SPXMonitorTest >> testWaitingWithoutADeadlineWhileEnteredTwiceIsAnErrorToo [

	monitor critical: [
		monitor critical: [ self should: [ monitor waitWhile: [ true ] ] raise: Error ] ]
]
