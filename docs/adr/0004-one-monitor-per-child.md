# One monitor guards a Child Process, shared by the Poller and its callers

The Poller and the Pharo Processes of the caller touch the same Child Process. We guard everything about a child, its three Streams included, with one monitor: a tick of the Poller is one critical section, and `waitForExit`, `upToEnd` and `nextPutAll:` wait on that monitor.

We tried the alternative where only the Poller's Pharo Process changes a child and every other process hands it a request through a queue, with no lock around a child at all. It worked, and we dropped it. It added about 250 lines and three synchronisation classes, made `kill` and `release` wait for the next tick, and added a way to hang: every request waits forever if the Poller's process dies. What it bought was protection against hazards no test could show.

## Consequences

- A low-priority Pharo Process preempted inside a child's monitor delays the Poller, and so every other child, until it runs again: Pharo's mutexes have no priority inheritance. We accept this; critical sections are short and never wait on the Shim.
- Waiting on a monitor that is entered twice would keep it taken. `SPXMonitor` signals an error in that case.
- Because the Poller is not the only one who can act on a child, an error in it is less grave, but it still must not stop the other children: a child whose servicing fails is given up.

## Considered options

- **One monitor per object** (child, input, each output). Where we started; lock ordering between them became a question with no good answer.
- **Only the Poller changes a child.** Described above.
