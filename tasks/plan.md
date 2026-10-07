# Plan: @std.async (round 4's base)

Spec: [docs/specs/std-async.md](../docs/specs/std-async.md); design session:
ASYNC_EXAMPLES.md (not committed).

1. **Yield pass-through** — the runtime installs pcall/xpcall/
   coroutine.resume/wrap that pass marked yields outward (and run a
   registered pump in the main thread). Tests with a fake scheduler.
2. **Core** — native poller (epoll/poll, monotonic clock) and the Lua
   scheduler: spawn, sleep, readable/writable, task wait/cancel, groups,
   all/race/settle, timeout/deadline/scope/shield, errors never lost,
   on_exit (runtime hook), task names and the SIGQUIT dump.
3. **Sync** — channels, select, semaphore, event, mutex.
4. **Integration** — time.sleep, @std.process (pidfd, pipes), fs.watch,
   @std.signal (async.signal), tty.read_key.
5. **Threads** — async.thread and async.threads (a Lua state per pthread,
   copied values), blocking file reads on the pool.
6. **Docs** — AGENTS.md, README, spec decisions.

Checkpoints after 2, after 4 and at the end: `sh tests/run.sh all`,
`xmake bootstrap`.
