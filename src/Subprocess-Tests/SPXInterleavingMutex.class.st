"
I am a Mutex that lets a test step in right after a critical section is left, where another Pharo Process waiting for me would run.
"
Class {
	#name : 'SPXInterleavingMutex',
	#superclass : 'Mutex',
	#instVars : [
		'afterNextExit'
	],
	#category : 'Subprocess-Tests-Fakes',
	#package : 'Subprocess-Tests',
	#tag : 'Fakes'
}

{ #category : 'interleaving' }
SPXInterleavingMutex >> afterNextExitDo: aBlock [

	afterNextExit := aBlock
]

{ #category : 'mutual exclusion' }
SPXInterleavingMutex >> critical: aBlock [

	^ [ super critical: aBlock ] ensure: [ self interleave ]
]

{ #category : 'private' }
SPXInterleavingMutex >> interleave [
	"Once only: what the block does may enter a critical section again"

	| action |
	action := afterNextExit.
	afterNextExit := nil.
	action ifNotNil: [ action value ]
]
