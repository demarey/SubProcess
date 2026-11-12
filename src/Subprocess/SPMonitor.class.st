"
I am a Monitor that can also wait with an overall deadline.
"
Class {
	#name : 'SPMonitor',
	#superclass : 'Monitor',
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'waiting' }
SPMonitor >> waitWhile: aBlock upTo: aDuration [
	"Wait while aBlock holds, but not longer than aDuration in total. Must be sent inside #critical:."

	| deadline remaining |
	deadline := Time millisecondClockValue + aDuration asMilliSeconds.
	[ aBlock value and: [ (remaining := deadline - Time millisecondClockValue) > 0 ] ] whileTrue: [
		self waitMaxMilliseconds: remaining ]
]
