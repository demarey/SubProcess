"
I am a Stream Wiring: where one Stream of a Child Process is connected. My subclasses are the possible wirings; they have no state, so two wirings of the same kind are equal.
"
Class {
	#name : 'SPXStreamWiring',
	#superclass : 'Object',
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPXStreamWiring class >> inherit [

	^ SPXInheritWiring new
]

{ #category : 'testing' }
SPXStreamWiring class >> isAbstract [

	^ self == SPXStreamWiring
]

{ #category : 'instance creation' }
SPXStreamWiring class >> null [

	^ SPXNullWiring new
]

{ #category : 'instance creation' }
SPXStreamWiring class >> pipe [

	^ SPXPipeWiring new
]

{ #category : 'comparing' }
SPXStreamWiring >> = anObject [

	^ self class = anObject class
]

{ #category : 'comparing' }
SPXStreamWiring >> hash [

	^ self class hash
]

{ #category : 'testing' }
SPXStreamWiring >> isPipe [

	^ false
]

{ #category : 'accessing' }
SPXStreamWiring >> shimCode [
	"The number the Shim knows me by"

	^ self subclassResponsibility
]
