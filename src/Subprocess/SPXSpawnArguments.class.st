"
I hold the strings of a Command in memory the Shim can read — as C strings and C arrays of strings — for the time of one spawn. The files of its Streams are an array of three C strings, stdin first, where a Stream wired to no file has the null pointer. Whoever creates me must send me #free.
"
Class {
	#name : 'SPXSpawnArguments',
	#superclass : 'Object',
	#instVars : [
		'program',
		'argumentVector',
		'environment',
		'workingDirectory',
		'paths'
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
	workingDirectory isNull ifFalse: [ workingDirectory free ].
	self pathOffsets do: [ :offset |
		| path |
		path := paths pointerAt: offset.
		path isNull ifFalse: [ path free ] ].
	paths free
]

{ #category : 'private' }
SPXSpawnArguments >> pathOffsets [
	"Where the C string of each Stream is in paths: stdin, stdout, stderr"

	^ (0 to: 2) collect: [ :index | index * FFIExternalType pointerSize + 1 ]
]

{ #category : 'accessing' }
SPXSpawnArguments >> paths [

	^ paths
]

{ #category : 'private' }
SPXSpawnArguments >> pathsOf: aCommand [

	| array |
	array := ExternalAddress allocate: 3 * FFIExternalType pointerSize.
	{ aCommand stdinWiring. aCommand stdoutWiring. aCommand stderrWiring } with: self pathOffsets do: [ :wiring :offset |
		array pointerAt: offset put: (wiring shimPath
				 ifNil: [ ExternalAddress null ]
				 ifNotNil: [ :path | ExternalAddress fromString: path ]) ].
	^ array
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
		                    ifNotNil: [ :path | ExternalAddress fromString: path ].
	paths := self pathsOf: aCommand
]

{ #category : 'accessing' }
SPXSpawnArguments >> workingDirectory [
	"The null pointer stands for the working directory of the image"

	^ workingDirectory
]
