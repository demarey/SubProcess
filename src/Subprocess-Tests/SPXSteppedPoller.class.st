"
I am a Poller that never runs by itself: tests step me with #tick.
"
Class {
	#name : 'SPXSteppedPoller',
	#superclass : 'SPXPoller',
	#instVars : [
		'pretendedSession'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'running' }
SPXSteppedPoller >> ensureRunning [
	"only when told"
]

{ #category : 'private' }
SPXSteppedPoller >> currentSession [

	^ pretendedSession ifNil: [ super currentSession ]
]

{ #category : 'running' }
SPXSteppedPoller >> pretendTheImageWasRestarted [

	pretendedSession := Object new
]
