"
I test that a system the Shim does not support is reported as such, with what is needed and what is there.
"
Class {
	#name : 'SPUnsupportedSystemTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'running' }
SPUnsupportedSystemTest >> glibc: aVersion [

	^ SPSystemVersion named: 'glibc' version: aVersion
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testASystemBelowTheMinimumIsReportedWithWhatIsNeededAndWhatIsThere [

	| message |
	message := [
	           SPUnsupportedSystem signalIfUnsupported: (SPFakePlatform needing: (self glibc: '2.29') having: (self glibc: '2.27')).
	           self fail: 'nothing was signalled' ]
		           on: SPUnsupportedSystem
		           do: [ :unsupported | unsupported messageText ].
	self assert: (message includesSubstring: 'not supported').
	self assert: (message includesSubstring: 'needs glibc 2.29 or later').
	self assert: (message includesSubstring: 'this system has glibc 2.27')
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testASystemAtOrAboveTheMinimumIsSupported [

	self
		shouldnt: [
			SPUnsupportedSystem signalIfUnsupported: (SPFakePlatform needing: (self glibc: '2.29') having: (self glibc: '2.29')).
			SPUnsupportedSystem signalIfUnsupported: (SPFakePlatform needing: (self glibc: '2.29') having: (self glibc: '2.35')) ]
		raise: SPUnsupportedSystem
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testASystemWhoseVersionIsNotKnownIsNotBlamed [

	self
		shouldnt: [ SPUnsupportedSystem signalIfUnsupported: (SPFakePlatform needing: (self glibc: '2.29') having: nil) ]
		raise: SPUnsupportedSystem
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testAnotherKindOfSystemIsReportedWithTheSupportedOnes [

	| message |
	message := [
	           SPUnsupportedSystem signalIfUnsupported: (SPFakePlatform needing: nil having: nil).
	           self fail: 'nothing was signalled' ]
		           on: SPUnsupportedSystem
		           do: [ :unsupported | unsupported messageText ].
	self assert: (message includesSubstring: 'Plan9').
	self assert: (message includesSubstring: 'macOS').
	self assert: (message includesSubstring: 'Linux').
	self assert: (message includesSubstring: 'Windows')
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testVersionsAreComparedNumberByNumber [

	self assert: (self glibc: '2.9') < (self glibc: '2.29').
	self assert: (self glibc: '10.14.6') < (self glibc: '10.15').
	self deny: (self glibc: '10.15.7') < (self glibc: '10.15').
	self deny: (self glibc: '26.7') < (self glibc: '10.15').
	self deny: (self glibc: '2.29') < (self glibc: '2.29')
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testThePlatformsKnowWhatTheShimNeeds [

	self assert: MacOSXPlatform new subprocessMinimumSystem printString equals: 'macOS 10.15'.
	self assert: UnixPlatform new subprocessMinimumSystem printString equals: 'glibc 2.29'.
	self assert: WinPlatform new subprocessMinimumSystem printString equals: 'Windows 10.0'
]

{ #category : 'tests' }
SPUnsupportedSystemTest >> testTheSystemTheTestsRunOnIsSupported [

	self shouldnt: [ SPUnsupportedSystem signalIfUnsupported: OSPlatform current ] raise: SPUnsupportedSystem.
	self assert: OSPlatform current subprocessSystemVersion isNotNil
]
