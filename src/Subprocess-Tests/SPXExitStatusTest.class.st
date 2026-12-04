Class {
	#name : 'SPXExitStatusTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXExitStatusTest >> testExitCodeZeroIsSuccess [

	self assert: (SPXExitStatus exitCode: 0) isSuccess
]

{ #category : 'tests' }
SPXExitStatusTest >> testNonZeroExitCodeIsNotSuccess [

	| status |
	status := SPXExitStatus exitCode: 3.
	self deny: status isSuccess.
	self assert: status exitCode equals: 3.
	self deny: status wasTerminatedBySignal
]

{ #category : 'tests' }
SPXExitStatusTest >> testPrintsHowTheChildEnded [

	self assert: (SPXExitStatus exitCode: 3) printString equals: 'exit code 3'.
	self assert: (SPXExitStatus terminationSignal: 9) printString equals: 'terminated by signal 9'
]

{ #category : 'tests' }
SPXExitStatusTest >> testStatusesEndingTheSameWayAreEqual [

	self assert: (SPXExitStatus exitCode: 2) equals: (SPXExitStatus exitCode: 2).
	self assert: (SPXExitStatus exitCode: 2) hash equals: (SPXExitStatus exitCode: 2) hash.
	self deny: (SPXExitStatus exitCode: 2) equals: (SPXExitStatus exitCode: 1).
	self deny: (SPXExitStatus exitCode: 9) equals: (SPXExitStatus terminationSignal: 9)
]

{ #category : 'tests' }
SPXExitStatusTest >> testTerminationBySignalIsNotSuccess [

	| status |
	status := SPXExitStatus terminationSignal: 9.
	self deny: status isSuccess.
	self assert: status wasTerminatedBySignal.
	self assert: status terminationSignal equals: 9.
	self assert: status exitCode isNil
]
