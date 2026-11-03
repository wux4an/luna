---
title: Concurrency
order: 60
---

# Concurrency

These modules run work at the same time. Luna has one event loop. A task waits for the loop, and the loop runs the other tasks while it waits.

| Module | What it is for |
|---|---|
| [`@std.async`] | Tasks, groups, channels, timeouts, semaphores and cancellation. |
| [`@std.signal`] | Handlers for the signals that the system sends a program. |

A wait happens only at a call that waits, such as [`async.sleep`] or `task:wait`. A loop that does not wait does not let other tasks run.

## See also

- [Run things at the same time](../guides/tasks.md): tasks in practice.
- [Run other programs](../guides/processes.md): waiting for programs.
