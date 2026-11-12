Class {
	#name : 'SPExitStatusTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPExitStatusTest >> testExitCodeZeroIsSuccess [

	self assert: (SPExitStatus exitCode: 0) isSuccess
]

{ #category : 'tests' }
SPExitStatusTest >> testNonZeroExitCodeIsNotSuccess [

	| status |
	status := SPExitStatus exitCode: 3.
	self deny: status isSuccess.
	self assert: status exitCode equals: 3.
	self deny: status wasTerminatedBySignal
]

{ #category : 'tests' }
SPExitStatusTest >> testPrintsHowTheChildEnded [

	self assert: (SPExitStatus exitCode: 3) printString equals: 'exit code 3'.
	self assert: (SPExitStatus terminationSignal: 9) printString equals: 'terminated by signal 9'
]

{ #category : 'tests' }
SPExitStatusTest >> testStatusesEndingTheSameWayAreEqual [

	self assert: (SPExitStatus exitCode: 2) equals: (SPExitStatus exitCode: 2).
	self assert: (SPExitStatus exitCode: 2) hash equals: (SPExitStatus exitCode: 2) hash.
	self deny: (SPExitStatus exitCode: 2) equals: (SPExitStatus exitCode: 1).
	self deny: (SPExitStatus exitCode: 9) equals: (SPExitStatus terminationSignal: 9)
]

{ #category : 'tests' }
SPExitStatusTest >> testTerminationBySignalIsNotSuccess [

	| status |
	status := SPExitStatus terminationSignal: 9.
	self deny: status isSuccess.
	self assert: status wasTerminatedBySignal.
	self assert: status terminationSignal equals: 9.
	self assert: status exitCode isNil
]
