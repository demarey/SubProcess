"
I hold the strings of a Command in memory the Shim can read — as C strings and C arrays of strings — for the time of one spawn. Whoever creates me must send me #free.
"
Class {
	#name : 'SPSpawnArguments',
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
SPSpawnArguments class >> command: aCommand environment: anEnvironment [

	^ self new setCommand: aCommand environment: anEnvironment
]

{ #category : 'accessing' }
SPSpawnArguments >> argumentVector [

	^ argumentVector
]

{ #category : 'accessing' }
SPSpawnArguments >> environment [
	"The null pointer stands for the environment of the image"

	^ environment
]

{ #category : 'initialization' }
SPSpawnArguments >> free [

	program free.
	argumentVector freeArrayOfStrings.
	environment isNull ifFalse: [ environment freeArrayOfStrings ].
	workingDirectory isNull ifFalse: [ workingDirectory free ]
]

{ #category : 'accessing' }
SPSpawnArguments >> program [

	^ program
]

{ #category : 'initialization' }
SPSpawnArguments >> setCommand: aCommand environment: anEnvironment [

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
SPSpawnArguments >> workingDirectory [
	"The null pointer stands for the working directory of the image"

	^ workingDirectory
]
