"
I describe how to load Subprocess: spawning and talking to operating-system child processes through a small C shim.
"
Class {
	#name : 'BaselineOfSubprocess',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfSubprocess',
	#package : 'BaselineOfSubprocess'
}

{ #category : 'baselines' }
BaselineOfSubprocess >> baseline: spec [

	<baseline>
	spec for: #common do: [
		spec postLoadDoIt: #installLibrary.
		spec
			package: 'Subprocess';
			package: 'Subprocess-Tests' with: [ spec requires: #( 'Subprocess' ) ].
		spec
			group: 'default' with: #( 'Subprocess' 'Subprocess-Tests' );
			group: 'core' with: #( 'Subprocess' ) ]
]

{ #category : 'actions' }
BaselineOfSubprocess >> installLibrary [
	"Fetch the C library unless it is already next to the image. Loading must not fail for want of a network: the library can also be built or copied by hand, see the README."

	[ (self class environment at: #SPXLibraryInstaller) current ensureInstalled ]
		on: Error
		do: [ :error |
			InformativeNotification signal: 'Subprocess: could not download the C library ('
				, error messageText asString , '). Build it or copy it next to the image, see the README.' ]
]
