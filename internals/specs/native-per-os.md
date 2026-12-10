# Spec: native `@std` code per operating system

Status: **implemented** (0.2.1). Companion of [`std-conventions.md`](std-conventions.md) ("Build manifest") and of
[`release-pipeline.md`](release-pipeline.md), phase 5b (the platform layers `src/std/os.h`, `winposix.h`, `winfs.h`).

## Objective

A native module's C used to hold every system in one file: `#ifdef _WIN32` ... `#elif defined(__linux__)` ... `#else`
(kqueue), with a few whole-system files (`win32.c`) that guarded themselves and were compiled, empty, everywhere.
Reading `@std.async`'s poller meant reading three pollers at once, and a file for one system was compiled, uselessly,
for the others.

Now **code that differs per system lives in files named for the system**, and the build compiles only the files of the
target's system. `native.c` stays the portable layer that binds C to Lua (arguments, tables, `nil, message, code`).

## The rule

A file of a module's own directory named `<part>_<system>.c`, where `<system>` is one of

| suffix | compiled for |
|---|---|
| `linux` | Linux targets |
| `darwin` | macOS targets |
| `windows` | Windows targets |
| `posix` | Linux and macOS (what they share) |

is compiled **only** for targets of that system. Every other file of the module (no suffix, headers, `native.c`)
compiles everywhere. The suffix is exact: `x_linuxy.c`, `x_win32.c` and `windows.c` are ordinary files.

- Files under `deps/<lib>/` are third-party code and never follow the rule (a library's own `foo_windows.c` is its
  business: its build system, or `build.conf`'s `source` lines, decides).
- `build.conf`'s `source` lines go through the rule too: a manifest may list `poll_linux.c` and a Windows target
  drops it.
- The rule is about the target's system, not the host's: `luna build -t windows/amd64` from Linux compiles
  `*_windows.c`.

### One rule, three implementations

The three ways a module is compiled each apply the same rule, and a test checks they agree:

| path | where |
|---|---|
| `luna build` (runtime, per target) | `runtime.std_for_system` and `runtime.std_sources(files, os)` in `src/cmd/build/runtime.lua`; `std_object` passes the target's `os` |
| the luna path (`luna build` in the repository, bootstrap, `luna task parity`) | `std_conf.for_system` and `std_conf.groups(dir, fs, os)` in `scripts/lib/std_conf.lua` (the host's system, `linux`, by default) |
| xmake (luna's own copy, `xmake bootstrap`) | `for_system` and `system_of(target)` in `scripts/xmake/std_build.lua` |

Tests: `tests/build/unit/runtime_test.lua` (the selection; a fixture module, `tests/build/fixtures/stdperos/`, whose
per-system files `#error` when compiled for another system, built for linux, macos and windows targets) and
`tests/build/unit/repo_lib_test.lua` (the three implementations give the same answer for every name and the luna
path's groups leave out the other systems' files).

## Decisions

1. **Suffix, not directory.** `poll_linux.c` beside `native.c`, not `linux/poll.c`: the module's files stay flat
   (every build already lists a directory's `*.c`), a rename shows in a diff, and the include rule (the module's
   directory) needs no change.
2. **The interface is a small internal header per module** (`poll.h`, `core.h`, `calendar.h`, `env.h`,
   `interfaces.h`), included with quotes. Its functions are `luna_<module>_<what>`, unique within the module, so
   they cannot clash in the `ld -r` join of the module's files (which merges sections of the same name: see
   AGENTS.md on `step` in zlib.c and zstd.c). Nothing is declared in `std/std.h`: other modules never see them.
   Statics in a per-system file keep names unique within their module too.
3. **What moved where.** Moved verbatim, behind a header: `@std.async`'s poller (`poll_linux.c`: epoll,
   `poll_darwin.c`: kqueue, `poll_windows.c`: handles and WSAPoll; `poll.h`), `@std.fs`'s FIFOs
   (`fifo_posix.c`, `fifo_windows.c`: named pipes) and `fs.watch` (`watch_linux.c`: inotify, `watch_darwin.c`: none,
   polling, `watch_windows.c`: ReadDirectoryChangesW; `core.h`), `@std.env`'s system calls (`env_posix.c`,
   `env_windows.c`: the environment block, the user, the executable, the processors; `env.h`), `@std.time`'s
   calendar (`calendar_posix.c`: the C library's, `calendar_windows.c`: its own rules; `calendar.h`), and
   `net.interfaces` (`interfaces_posix.c`, `interfaces_windows.c`).
4. **Whole-alternative cores.** `@std.process`, `@std.signal` and `@std.tty` were two complete implementations
   of one core, one per kind of system. They are `spawn_posix.c`/`spawn_windows.c`,
   `signal_posix.c`/`signal_windows.c` and `tty_posix.c`/`tty_windows.c`, each exporting
   `luna_<module>_core_open(L)` (declared in the module's `core.h`); `native.c` is the module's entry
   (`luaopen_std_<module>_native`) and calls it. Their bodies are the binding code too: separating the Lua binding from
   the system calls inside them would be a rewrite, not a move, and this change is a refactor.
5. **Small `#if`s stay inline.** A branch of a few lines (a clock, `process_start`, a constant) is clearer where it
   is than in two files. `@std.sandbox` and `@std.async`'s thread start have only such branches. `@std.net`'s
   Windows layer is Winsock written as macros that every function of `native.c` reads (the socket calls become
   wrappers whose body reads as the POSIX one), so splitting it needs that layer in a header of its own first; only
   `interfaces()` was self-contained and moved. The next split starts there.
6. **No behavior change.** The bytes of every function are the old ones; the suites of Linux, macOS and Windows are
   the proof, and the reproducible build and the bootstrap's gen 2 == gen 3 stay true (the files compiled for Linux
   differ from before only by the join order of their objects).
7. **A file for a system no target has** (`_freebsd.c`) is not a system: its suffix is not one of the four, so it
   is an ordinary file and compiles everywhere. A new system is a new suffix in all three implementations and in
   this table.
