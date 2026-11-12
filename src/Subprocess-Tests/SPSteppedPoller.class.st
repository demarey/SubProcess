"
I am a Poller that never runs by itself: tests step me with #tick.
"
Class {
	#name : 'SPSteppedPoller',
	#superclass : 'SPPoller',
	#instVars : [
		'pretendedSession'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'running' }
SPSteppedPoller >> ensureRunning [
	"only when told"
]

{ #category : 'private' }
SPSteppedPoller >> currentSession [

	^ pretendedSession ifNil: [ super currentSession ]
]

{ #category : 'running' }
SPSteppedPoller >> pretendTheImageWasRestarted [

	pretendedSession := Object new
]
