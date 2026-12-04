"
I am what the Shim answers when it has spawned a Child Process: the identifier of the process and the identifier of each Stream that is piped to the image, nil for the others.

The Shim keeps nothing, so whoever receives me takes the identifiers and from then on is the one who knows which of them may still be used. I only carry them from the Shim to their owners.
"
Class {
	#name : 'SPXChildIdentifiers',
	#superclass : 'Object',
	#instVars : [
		'process',
		'stdin',
		'stdout',
		'stderr'
	],
	#category : 'Subprocess-Children',
	#package : 'Subprocess',
	#tag : 'Children'
}

{ #category : 'instance creation' }
SPXChildIdentifiers class >> process: aProcessId stdin: stdinId stdout: stdoutId stderr: stderrId [

	^ self new setProcess: aProcessId stdin: stdinId stdout: stdoutId stderr: stderrId
]

{ #category : 'accessing' }
SPXChildIdentifiers >> process [

	^ process
]

{ #category : 'initialization' }
SPXChildIdentifiers >> setProcess: aProcessId stdin: stdinId stdout: stdoutId stderr: stderrId [

	process := aProcessId.
	stdin := stdinId.
	stdout := stdoutId.
	stderr := stderrId
]

{ #category : 'accessing' }
SPXChildIdentifiers >> stderr [
	"nil if stderr is not piped to the image"

	^ stderr
]

{ #category : 'accessing' }
SPXChildIdentifiers >> stdin [
	"nil if stdin is not piped to the image"

	^ stdin
]

{ #category : 'accessing' }
SPXChildIdentifiers >> stdout [
	"nil if stdout is not piped to the image"

	^ stdout
]
