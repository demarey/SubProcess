"
I evaluate the callbacks of one Child Process, one after the other, in a Pharo Process of my own. So a slow callback delays neither the Poller nor the callbacks of other Child Processes, and callbacks are evaluated in the order they were scheduled.

My Pharo Process exists only while there is something to deliver.
"
Class {
	#name : 'SPXDeliveryQueue',
	#superclass : 'Object',
	#instVars : [
		'scheduled',
		'process',
		'mutex'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'private' }
SPXDeliveryQueue >> deliverAll [

	[ self nextOrStop ifNil: [ ^ self ] ifNotNil: [ :delivery | delivery value ] ] repeat
]

{ #category : 'initialization' }
SPXDeliveryQueue >> initialize [

	super initialize.
	scheduled := OrderedCollection new.
	mutex := Mutex new
]

{ #category : 'private' }
SPXDeliveryQueue >> nextOrStop [
	"Taking the last delivery and forgetting my process must be one step, or a delivery scheduled in between would never be made"

	^ mutex critical: [
		  scheduled
			  ifEmpty: [ process := nil ]
			  ifNotEmpty: [ scheduled removeFirst ] ]
]

{ #category : 'scheduling' }
SPXDeliveryQueue >> schedule: aBlock [

	mutex critical: [
		scheduled add: aBlock.
		process ifNil: [
			process := [ self deliverAll ] forkAt: Processor userSchedulingPriority named: 'Subprocess callbacks' ] ]
]
