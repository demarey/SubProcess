# Poll the shim from Pharo instead of signalling a VM semaphore

The Pharo VM interpreter is single-threaded, so the shim must never block. We chose to make every shim call non-blocking and have one Pharo Process (the Poller) poll all live Child Processes with an adaptive delay, rather than having the shim signal an external VM semaphore from a helper thread or using threaded FFI. Polling costs a little latency and idle CPU, but it needs no threads, no dependency on VM internals, and behaves identically on macOS, Linux and Windows.

The Pharo object API hides the Poller, so a semaphore-driven implementation can replace it later without changing callers.
