"
I am the stdin of a Child Process, seen from the image.

	child stdin nextPutAll: #[1 2 3].
	child stdin nextPutAllText: 'hello'.
	child stdin close.

Writing suspends the active Pharo Process until the Child Process has accepted everything; the Poller does the actual writing. If the Child Process no longer reads its stdin, the writer gets an SPBrokenPipe.
"
Class {
	#name : 'SPChildInput',
	#superclass : 'Object',
	#instVars : [
		'unsent',
		'sentCount',
		'closeRequested',
		'closed',
		'breakage',
		'monitor'
	],
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'instance creation' }
SPChildInput class >> closed [
	"An input nothing can be written to, because it is not piped to the image"

	^ self new setClosed
]

{ #category : 'instance creation' }
SPChildInput class >> wiredIf: isPiped [

	^ isPiped
		  ifTrue: [ self new ]
		  ifFalse: [ self closed ]
]

{ #category : 'servicing' }
SPChildInput >> abandon [
	"The image is no longer attached to the Child Process: nothing can be written any more"

	monitor critical: [
		self breakBecause: 'The child process is no longer attached'.
		closed := true.
		monitor signalAll ]
]

{ #category : 'private' }
SPChildInput >> breakBecause: aReason [
	"Fail the waiting writer and every later one"

	breakage := aReason.
	unsent := #[  ].
	sentCount := 0
]

{ #category : 'writing' }
SPChildInput >> close [
	"End the input of the Child Process, once everything written so far has been accepted. Does not wait."

	monitor critical: [ closeRequested := true ]
]

{ #category : 'private' }
SPChildInput >> closeOn: aHandle of: aShim [
	"Answer whether I am closed now: the Shim may still be delivering what it accepted"

	^ closed := aShim closeStdin: aHandle
]

{ #category : 'servicing' }
SPChildInput >> flushTo: aHandle of: aShim [
	"Sent by the Poller. Answer whether anything happened."

	^ monitor critical: [
		  | progressed |
		  progressed := self hasWork and: [ self sendTo: aHandle of: aShim ].
		  progressed ifTrue: [ monitor signalAll ].
		  progressed ]
]

{ #category : 'testing' }
SPChildInput >> hasUnsent [

	^ sentCount < unsent size
]

{ #category : 'testing' }
SPChildInput >> hasWork [
	"Whether the Poller still has something to do for me"

	^ closed not and: [ self hasUnsent or: [ closeRequested ] ]
]

{ #category : 'initialization' }
SPChildInput >> initialize [

	super initialize.
	unsent := #[  ].
	sentCount := 0.
	closeRequested := false.
	closed := false.
	monitor := SPMonitor new
]

{ #category : 'writing' }
SPChildInput >> nextPutAll: bytes [
	"Suspends the active Pharo Process until the Child Process has accepted all bytes"

	monitor critical: [
		self refuseIfUnwritable.
		unsent := (unsent allButFirst: sentCount) , bytes.
		sentCount := 0.
		monitor waitWhile: [ self hasUnsent ].
		self refuseIfBroken ]
]

{ #category : 'writing' }
SPChildInput >> nextPutAllText: aString [
	"Write aString as UTF-8"

	self nextPutAll: aString utf8Encoded
]

{ #category : 'private' }
SPChildInput >> refuseIfBroken [

	breakage ifNotNil: [ SPBrokenPipe signal: breakage ]
]

{ #category : 'private' }
SPChildInput >> refuseIfUnwritable [

	self refuseIfBroken.
	(closed or: [ closeRequested ]) ifTrue: [ SPBrokenPipe signal: 'stdin is closed' ]
]

{ #category : 'private' }
SPChildInput >> sendTo: aHandle of: aShim [
	"Answer whether anything happened"

	| accepted |
	self hasUnsent ifFalse: [ ^ self closeOn: aHandle of: aShim ].
	accepted := [ aShim write: unsent startingAt: sentCount + 1 to: aHandle ]
		            on: SPBrokenPipe
		            do: [ :broken |
			            self breakBecause: broken messageText.
			            closed := true.
			            ^ true ].
	sentCount := sentCount + accepted.
	^ accepted > 0
]

{ #category : 'initialization' }
SPChildInput >> setClosed [

	closed := true
]
