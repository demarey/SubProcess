Class {
	#name : 'SPResultTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPResultTest >> testDecodesOutputAsUtf8 [

	| result |
	result := SPResult
		          exitStatus: (SPExitStatus exitCode: 0)
		          stdout: 'héllo' utf8Encoded
		          stderr: 'wärning' utf8Encoded.
	self assert: result stdoutString equals: 'héllo'.
	self assert: result stderrString equals: 'wärning'
]

{ #category : 'tests' }
SPResultTest >> testInvalidUtf8IsReplacedInsteadOfFailing [

	| result |
	result := SPResult
		          exitStatus: (SPExitStatus exitCode: 0)
		          stdout: #[ 97 255 98 ]
		          stderr: #[  ].
	self assert: result stdoutString size equals: 3.
	self assert: result stdoutString first equals: $a.
	self assert: result stdoutString last equals: $b
]

{ #category : 'tests' }
SPResultTest >> testKeepsTheRawBytes [

	| result |
	result := SPResult
		          exitStatus: (SPExitStatus exitCode: 0)
		          stdout: #[ 1 2 3 ]
		          stderr: #[ 4 ].
	self assert: result stdout equals: #[ 1 2 3 ].
	self assert: result stderr equals: #[ 4 ]
]

{ #category : 'tests' }
SPResultTest >> testSucceedsWhenItsExitStatusDoes [

	self assert: (SPResult exitStatus: (SPExitStatus exitCode: 0) stdout: #[  ] stderr: #[  ]) isSuccess.
	self deny: (SPResult exitStatus: (SPExitStatus exitCode: 1) stdout: #[  ] stderr: #[  ]) isSuccess
]
