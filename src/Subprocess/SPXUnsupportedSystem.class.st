"
I am signalled when the Shim cannot be loaded because the operating system is not one it supports: older than what it needs, or of another kind. My message says what is needed and what is there.

What is needed is known by each platform (see OSPlatform>>#subprocessMinimumSystem and its overrides): macOS 10.15 because the Shim sets the working directory of a child with posix_spawn_file_actions_addchdir_np, glibc 2.24 because posix_spawn reports a missing program since then, Windows 10 because it needs the Universal C Runtime.
"
Class {
	#name : 'SPXUnsupportedSystem',
	#superclass : 'SPXError',
	#category : 'Subprocess-Errors',
	#package : 'Subprocess',
	#tag : 'Errors'
}

{ #category : 'signalling' }
SPXUnsupportedSystem class >> signalIfUnsupported: aPlatform [
	"Signal if aPlatform is known not to support the Shim. A system whose version cannot be found out is not blamed."

	| minimum found |
	minimum := aPlatform subprocessMinimumSystem.
	minimum ifNil: [ ^ self signalUnknown: aPlatform ].
	found := aPlatform subprocessSystemVersion.
	(found isNotNil and: [ found < minimum ]) ifTrue: [ ^ self signalNeeds: minimum has: found ]
]

{ #category : 'signalling' }
SPXUnsupportedSystem class >> signalNeeds: aSystemVersion has: anotherSystemVersion [

	^ self signal: 'Subprocess is not supported on this system: it needs ' , aSystemVersion printString
		  , ' or later, this system has ' , anotherSystemVersion printString , '.'
]

{ #category : 'signalling' }
SPXUnsupportedSystem class >> signalUnknown: aPlatform [

	^ self signal: 'Subprocess is not supported on this system (' , aPlatform family asString
		  , '): it runs on macOS, on Linux with glibc, and on Windows.'
]
