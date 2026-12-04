"Loads Subprocess from the repository named by the environment variable SPX_REPOSITORY (default: the
working directory), runs its tests and exits with 0 only if all of them pass.

  SPX_TEST_HELPER=/path/to/spx_test_helper pharo Pharo.image st scripts/run-pharo-tests.st

The shim library must be next to the image; without SPX_TEST_HELPER the end-to-end tests are skipped."
| out repository result |
out := Stdio stdout.
repository := (OSEnvironment current at: 'SPX_REPOSITORY' ifAbsent: [ FileSystem workingDirectory fullName ]) asFileReference.
[
Metacello new
	baseline: 'Subprocess';
	repository: 'tonel://' , (repository / 'src') fullName;
	load.
result := TestResult new.
((PackageOrganizer default packageNamed: 'Subprocess-Tests') definedClasses
	 select: [ :each | (each inheritsFrom: TestCase) and: [ each isAbstract not ] ])
	do: [ :each | each buildSuite tests do: [ :test | test run: result ] ].
(result failures asArray , result errors asArray) do: [ :test | out << 'FAILED ' << test printString; lf ].
out << result printString; lf; flush.
Smalltalk exit: (result hasPassed ifTrue: [ 0 ] ifFalse: [ 1 ]) ]
	on: Error
	do: [ :error |
		out << 'ERROR ' << error class name << ': ' << error messageText asString; lf; flush.
		Smalltalk exit: 2 ]
