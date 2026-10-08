# Todo: @std.async

- [x] **T1: yield pass-through in the runtime**
- [x] **T2: core** (poller, scheduler, tasks, groups, scopes, on_exit)
- [x] Checkpoint 1
- [x] **T3: sync** (channels, select, semaphore, event, mutex)

T4 was one task over six modules; it is split by module. Every slice: a
failing test first, `sh tests/run.sh std:async,<module>` green (also as a
binary), one commit. A module never requires `@std.async`: it waits through
it only when the program loaded it (`package.loaded["@std.async"]`), so a
binary without tasks links nothing new.

- [x] **T4a: waiting on several descriptors** (`async.lua`)
  - Acceptance: one wait on a set of (fd, "r"/"w") plus a timeout, fired by
    the first ready; `readable`/`writable` built on it; a cancelled wait
    leaves no descriptor registered.
  - Verify: `std:async`.
- [x] **T4b: time.sleep** (`time.lua`)
  - Acceptance: in a task, `time.sleep` lets the others run (two tasks
    sleeping 50 ms end in ~50 ms); without `@std.async` it is unchanged.
  - Verify: `std:async,time`.
- [x] **T4c: @std.process** (`native.c`, `process.lua`)
  - Acceptance: `process.run`, `child:wait`, `child:read`, `child:lines`
    and `child:write` in tasks run concurrently (three `run`s of a 0.2 s
    program take ~0.2 s); `timeout`/`grace` keep their behavior; a task
    cancelled during `process.run` kills its child; the exit is seen
    through a pidfd (polling every 5 ms if the kernel has none).
  - Design: each blocking C method gains a step mode that returns the
    descriptors (and the deadline) it would wait on instead of calling
    poll; `process.lua` loops on it with T4a's wait. The deadline state
    lives in the child, so a step resumes where the last one stopped.
  - Verify: `std:async,process`; `tests/run.sh build` (binaries with
    process and without async).
- [x] **T4d: fs.watch and tty.read_key** (`fs.lua`, `tty.lua` + their cores)
  - Acceptance: `watcher:wait` (inotify descriptor, or the polling pause)
    and `tty.read_key` wait through async in a task; timeouts unchanged.
  - Verify: `std:async,fs,tty`, `watch`.
- [x] **T4e: async.signal and the SIGQUIT dump** (`async.lua`, `signal.lua`)
  - Acceptance: `async.signal("TERM")` waits for the signal in a task and
    in the main code; SIGQUIT prints `async.dump()` to stderr and the
    program goes on, only while SIGQUIT has its default disposition (the
    user's choice, 2026-10-07).
  - Verify: `std:async,signal`.
- [ ] Checkpoint 2: `sh tests/run.sh all`, `xmake bootstrap`, review with the user
  - 2026-10-07: all 9 suites green; bootstrap at its fixed point (gen 2 ==
    gen 3). Under gen 3 the Ctrl-C test of `luna test` failed once (the
    test file did not start within 10 s, the suite took 21.6 s instead of
    10 s); 5 reruns (3 with gen 3) passed. Not reproduced: watch it.
  - Waiting for the user's review.
- [ ] **T5: threads** (async.thread, async.threads)
- [ ] **T6: docs** (AGENTS.md, README, spec decisions)
- [ ] Final checkpoint; archive the plan in `tasks/archive/std-async/`
