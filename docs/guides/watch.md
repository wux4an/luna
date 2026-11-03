---
title: Restart on every save
order: 10
---

# Restart on every save

`luna run --watch` restarts a script when a file that the script loaded changes. `luna test --watch` runs the affected test files again in the same way. Use them while you change code, so that the output always matches the files on disk.

## Restart a script

Start the script with `--watch`:

```sh
luna run --watch app.lua
```

Luna runs the script, then waits. When you save a file that the script loaded, luna runs the script again. Press `Ctrl-C` to stop the watcher. This is what a session looks like after one save that changes `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

If the script fails, luna prints the error and keeps watching. Save the fix, and luna runs the script again.

## Run the project's entry

In a project, leave out the file. Luna runs the entry from `[build] entry`, which is `src/main.lua` by default:

```sh
luna run --watch
```

Luna also restarts the script when `Luna.toml` changes.

## Clear the screen before each run

Add `--clear` so that each run starts on an empty screen:

```sh
luna run --watch --clear
```

## Run the tests on every save

`luna test --watch` runs the test files once. After that, it runs again only the test files that load a changed file, and the test files that are added:

```sh
luna test --watch
```

Add `--clear` in the same way: `luna test --watch --clear`.

## What can go wrong

- A change to a file that the script does not load does not restart it. Luna watches the Lua modules that the script loads with `require`, and the files that [`@std.embed`] reads. A file that the script opens with [`@std.fs`] is not watched.
- A test file that does not load a changed file does not run again.

## See also

- [Organize and filter tests](tests.md): the options of `luna test`.
- [Read, write and watch files](files.md): watching a directory from your own code.
