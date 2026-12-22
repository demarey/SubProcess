Class {
	#name : 'SPXResultTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXResultTest >> testDecodesOutputAsUtf8 [

	| result |
	result := SPXResult
		          exitStatus: (SPXExitStatus exitCode: 0)
		          stdout: 'héllo' utf8Encoded
		          stderr: 'wärning' utf8Encoded.
	self assert: result stdoutString equals: 'héllo'.
	self assert: result stderrString equals: 'wärning'
]

{ #category : 'tests' }
SPXResultTest >> testInvalidUtf8IsReplacedInsteadOfFailing [

	| result |
	result := SPXResult
		          exitStatus: (SPXExitStatus exitCode: 0)
		          stdout: #[ 97 255 98 ]
		          stderr: #[  ].
	self assert: result stdoutString size equals: 3.
	self assert: result stdoutString first equals: $a.
	self assert: result stdoutString last equals: $b
]

{ #category : 'tests' }
SPXResultTest >> testKeepsTheRawBytes [

	| result |
	result := SPXResult
		          exitStatus: (SPXExitStatus exitCode: 0)
		          stdout: #[ 1 2 3 ]
		          stderr: #[ 4 ].
	self assert: result stdout equals: #[ 1 2 3 ].
	self assert: result stderr equals: #[ 4 ]
]

{ #category : 'tests' }
SPXResultTest >> testSucceedsWhenItsExitStatusDoes [

	self assert: (SPXResult exitStatus: (SPXExitStatus exitCode: 0) stdout: #[  ] stderr: #[  ]) isSuccess.
	self deny: (SPXResult exitStatus: (SPXExitStatus exitCode: 1) stdout: #[  ] stderr: #[  ]) isSuccess
]

{ #category : 'tests' }
SPXResultTest >> testTheExitCodeIsTheOneOfTheExitStatus [

	self assert: (SPXResult exitStatus: (SPXExitStatus exitCode: 3) stdout: #[  ] stderr: #[  ]) exitCode equals: 3.
	self assert: (SPXResult exitStatus: (SPXExitStatus terminationSignal: 9) stdout: #[  ] stderr: #[  ]) exitCode isNil
]
