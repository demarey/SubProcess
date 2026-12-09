"
I am a Stream Wiring: where one Stream of a Child Process is connected. My subclasses are the possible wirings. Only a file wiring has state, its file; two other wirings of the same kind are equal.
"
Class {
	#name : 'SPXStreamWiring',
	#superclass : 'Object',
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'instance creation' }
SPXStreamWiring class >> file: aFileReferenceOrPath [

	^ SPXFileWiring file: aFileReferenceOrPath
]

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

{ #category : 'printing' }
SPXStreamWiring >> printRedirection: anOperator on: aStream [
	"Show where I connect a Stream as a shell would, anOperator being '<', '>' or '2>'. Only a file is shown."
]

{ #category : 'accessing' }
SPXStreamWiring >> shimCode [
	"The number the Shim knows me by"

	^ self subclassResponsibility
]

{ #category : 'accessing' }
SPXStreamWiring >> shimPath [
	"The file the Shim connects the Stream to, or nil"

	^ nil
]
