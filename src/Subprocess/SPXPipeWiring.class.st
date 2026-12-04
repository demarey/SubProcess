"
I am the Stream Wiring where the Stream is connected to the image, which reads or writes it.
"
Class {
	#name : 'SPXPipeWiring',
	#superclass : 'SPXStreamWiring',
	#category : 'Subprocess-Commands',
	#package : 'Subprocess',
	#tag : 'Commands'
}

{ #category : 'testing' }
SPXPipeWiring >> isPipe [

	^ true
]

{ #category : 'accessing' }
SPXPipeWiring >> shimCode [

	^ 0
]
