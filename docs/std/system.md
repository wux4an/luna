---
title: Files and the system
order: 10
---

# Files and the system

These modules work with the paths, files, environment and processes of the machine. They are the ones a program needs first: most command-line tools use all of them.

| Module | What it is for |
|---|---|
| [`@std.path`] | Joins, splits and cleans paths as text. It does not read the disk. |
| [`@std.fs`] | Reads, writes, lists, copies and watches files and directories. |
| [`@std.env`] | Reads and sets environment variables, and finds the home, cache, configuration and temporary directories. |
| [`@std.process`] | Runs other programs, reads their output and talks to them while they run. |
| [`@std.time`] | The current time, the monotonic clock, durations and sleep. |
| [`@std.signal`] | Handles the signals that the system sends, such as `INT` from Ctrl-C. |
| [`@std.tty`] | Terminals: colors, the cursor, the screen size and the keys that a person presses. |

Each function that can fail returns `nil`, a message and a code. [`fs.exists`] follows links, so it is false for a broken link.

## See also

- [Read, write and watch files](../guides/files.md): files in practice.
- [Run other programs](../guides/processes.md): processes in practice.
- [Restart on every save](../guides/watch.md): the watcher of `luna run --watch`.
