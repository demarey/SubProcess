"
I am a Stream Wiring: where one Stream of a Child Process is connected. My subclasses are the possible wirings; they have no state, so two wirings of the same kind are equal.
"
Class {
	#name : 'SPStreamWiring',
	#superclass : 'Object',
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPStreamWiring class >> inherit [

	^ SPInheritWiring new
]

{ #category : 'testing' }
SPStreamWiring class >> isAbstract [

	^ self == SPStreamWiring
]

{ #category : 'instance creation' }
SPStreamWiring class >> null [

	^ SPNullWiring new
]

{ #category : 'instance creation' }
SPStreamWiring class >> pipe [

	^ SPPipeWiring new
]

{ #category : 'comparing' }
SPStreamWiring >> = anObject [

	^ self class = anObject class
]

{ #category : 'comparing' }
SPStreamWiring >> hash [

	^ self class hash
]

{ #category : 'testing' }
SPStreamWiring >> isPipe [

	^ false
]

{ #category : 'accessing' }
SPStreamWiring >> shimCode [
	"The number the Shim knows me by"

	^ self subclassResponsibility
]
