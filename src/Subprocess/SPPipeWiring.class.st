"
I am the Stream Wiring where the Stream is connected to the image, which reads or writes it.
"
Class {
	#name : 'SPPipeWiring',
	#superclass : 'SPStreamWiring',
	#category : 'Subprocess',
	#package : 'Subprocess'
}

{ #category : 'testing' }
SPPipeWiring >> isPipe [

	^ true
]

{ #category : 'accessing' }
SPPipeWiring >> shimCode [

	^ 0
]
