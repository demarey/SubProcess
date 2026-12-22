"
I am a Monitor that can also wait with an overall deadline, and that refuses to wait while it is entered more than once.

Waiting gives a monitor up one level only. A Pharo Process that waits after entering twice keeps the monitor taken while it sleeps, so whoever must change what it waits for can never enter: a silent deadlock. I make that an error at once.
"
Class {
	#name : 'SPXMonitor',
	#superclass : 'Monitor',
	#category : 'Subprocess-Servicing',
	#package : 'Subprocess',
	#tag : 'Servicing'
}

{ #category : 'waiting' }
SPXMonitor >> waitWhile: aBlock upTo: aDuration [
	"Wait while aBlock holds, but not longer than aDuration in total. Must be sent inside #critical:."

	| deadline remaining |
	SPXError refuseNumberAsDuration: aDuration.
	deadline := Time millisecondClockValue + aDuration asMilliSeconds.
	[ aBlock value and: [ (remaining := deadline - Time millisecondClockValue) > 0 ] ] whileTrue: [
		self waitMaxMilliseconds: remaining ]
]

{ #category : 'private' }
SPXMonitor >> exitAndWaitInQueue: anOrderedCollection maxMilliseconds: anIntegerOrNil [

	nestingLevel > 1 ifTrue: [
		self error: 'Waiting on a monitor that is entered ' , nestingLevel printString , ' times would never give it up' ].
	^ super exitAndWaitInQueue: anOrderedCollection maxMilliseconds: anIntegerOrNil
]
