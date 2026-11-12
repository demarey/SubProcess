"
I am a Poller that never runs by itself: tests step me with #tick.
"
Class {
	#name : 'SPSteppedPoller',
	#superclass : 'SPPoller',
	#category : 'Subprocess-Tests',
	#package : 'Subprocess-Tests'
}

{ #category : 'running' }
SPSteppedPoller >> ensureRunning [
	"only when told"
]
