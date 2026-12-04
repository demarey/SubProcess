"
I hold the strings of a Command in memory the Shim can read — as C strings and C arrays of strings — for the time of one spawn. Whoever creates me must send me #free.
"
Class {
	#name : 'SPXSpawnArguments',
	#superclass : 'Object',
	#instVars : [
		'program',
		'argumentVector',
		'environment',
		'workingDirectory'
	],
	#category : 'Subprocess-Backend',
	#package : 'Subprocess',
	#tag : 'Backend'
}

{ #category : 'instance creation' }
SPXSpawnArguments class >> command: aCommand environment: anEnvironment [

	^ self new setCommand: aCommand environment: anEnvironment
]

{ #category : 'accessing' }
SPXSpawnArguments >> argumentVector [

	^ argumentVector
]

{ #category : 'accessing' }
SPXSpawnArguments >> environment [
	"The null pointer stands for the environment of the image"

	^ environment
]

{ #category : 'initialization' }
SPXSpawnArguments >> free [

	program free.
	argumentVector freeArrayOfStrings.
	environment isNull ifFalse: [ environment freeArrayOfStrings ].
	workingDirectory isNull ifFalse: [ workingDirectory free ]
]

{ #category : 'accessing' }
SPXSpawnArguments >> program [

	^ program
]

{ #category : 'initialization' }
SPXSpawnArguments >> setCommand: aCommand environment: anEnvironment [

	program := ExternalAddress fromString: aCommand program.
	argumentVector := ExternalAddress arrayOfStringsFrom: aCommand argumentVector.
	environment := anEnvironment
		               ifNil: [ ExternalAddress null ]
		               ifNotNil: [ ExternalAddress arrayOfStringsFrom: anEnvironment ].
	workingDirectory := aCommand workingDirectory
		                    ifNil: [ ExternalAddress null ]
		                    ifNotNil: [ :path | ExternalAddress fromString: path ]
]

{ #category : 'accessing' }
SPXSpawnArguments >> workingDirectory [
	"The null pointer stands for the working directory of the image"

	^ workingDirectory
]
