Class {
	#name : 'SPXSpawnerTest',
	#superclass : 'TestCase',
	#category : 'Subprocess-Tests-Tests',
	#package : 'Subprocess-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
SPXSpawnerTest >> testUnloadingForgetsTheSessionRegistration [
	"Removing a class sends it #unload. A registration left behind names a class that no longer exists, and every start of the image fails on it."

	[
	SPXSpawner unload.
	self deny: (SessionManager default hasRegistered: SPXSpawner name) ]
		ensure: [ SPXSpawner initialize ]
]
