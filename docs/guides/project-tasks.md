---
title: Run the jobs of a project
order: 80
---

# Run the jobs of a project

A project repeats some jobs: generate a file, check everything before a commit, build the release. Name each job in `Luna.toml`, and run it with `luna task <name>`. Luna runs the tasks one at a time, with no shell, the same way on every system. This guide shows how to declare tasks, join them, pass arguments and read a failure.

## Declare a task

A task is a table under `[tasks]`, and its key is its name. A task runs a Lua file with `script`, or luna itself with `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` runs `luna test`. `script = "scripts/gen.lua"` runs `luna run scripts/gen.lua`, from the project's root, so the script sees the same modules as your own `luna run`. A task has at most one of `script` and `luna`.

Run `luna task` without a name to list the tasks, sorted by name. The list shows each `desc`:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Run a task with its name:

```sh
luna task gen
```

```text
▸ gen
```

Luna prints the header `▸ gen` on stderr before each task. The task uses the terminal's input and output. A name uses lowercase letters and digits, with `_`, `:` and `-` after the first character, and at most 64 characters: `db:seed` and `gen-docs` are names. A `desc` is one line of text, without control characters.

## Run other tasks first

`depends` lists the tasks that run before this one, in the order written. A task with only `depends` is a group: it runs nothing itself.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Each task runs once, even when several tasks depend on it. Use `--dry-run` to see the order without running anything:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

A group prints its header when its turn comes, after its `depends`. In the example, `check` prints its header last.

## Run several tasks

Give several names to run them in the order given. A task that is already done in the same call does not run again, so `luna task gen check` runs `gen` once:

```sh
luna task gen check
```

## Pass arguments to a task

Put the arguments after `--`. They go to the one task you named, never to its `depends`:

```sh
luna task gen -- --fast
```

A `script` task reads them in `arg` and `...`. A `luna` task gets them after its own arguments, so `luna task test -- --filter fs` runs `luna test --filter fs`. Arguments after `--` need exactly one task name (a name given twice counts once), and that task must run a `script` or `luna`, not only group others. Otherwise luna prints a usage error and exits with `2`.

## Set the environment

`env` adds variables to the task's environment. Luna sets `LUNA_TASK` to the task's name for every task, so a script can tell how it started:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

A script reads the variable with [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

The task also sees the variables of the process that started `luna task`. A task cannot run a program of the host. If a job needs one, start it from a `script` with [`@std.process`]. Luna also sets `LUNA_TASK_STACK` to the running tasks, each with the root of its project, and `env` cannot change it or `LUNA_TASK`. A task that starts `luna task` again cannot reach a task of the same project that is already running: luna refuses it with `E1002` and shows the path. This guards against recursion by accident, through luna and `Luna.toml`; a script that clears the variable (with `env` or `clear_env` for the program it starts) is on its own.

## Read a failure

The first task that fails stops the run. Luna prints the error `E1007` and exits with the task's own exit code, so a script or a CI job sees the same number:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

A task that a signal kills ends the run with `128` plus the signal's number. These errors have a code too:

| Code | Problem |
|---|---|
| `E1001` | A name is not a task. The message suggests the closest name. |
| `E1002` | Tasks depend on each other in a circle. The message shows the whole circle. It is also the error of a task that starts `luna task` again and would reach a task that is already running. |
| `E1003` | `depends` names a task that does not exist. |
| `E1004` | The file of `script` does not exist when the task is about to run. |
| `E1005` | A task has both `script` and `luna`. |
| `E1006` | A task has nothing to run and no `depends`. |
| `E1007` | A task failed. |
| `E1008` | A name does not match the pattern. |

Luna checks the whole `[tasks]` table when it loads `Luna.toml`, for every command. A typo in `depends` or a circle is an error before any task runs. A `script` file may be created by an earlier task, so a missing file is an error only when its task is about to run.

## Stop with Ctrl-C

Press Ctrl-C to stop a task. Luna sends the signal to the task and to everything the task started, and the next tasks do not run. `luna task` ends by the same signal, so a shell shows the exit code `130` for Ctrl-C. A task can read the keyboard or change the terminal's mode: luna gives it the terminal while it runs.

## Start from a new project

`luna init` writes a `check` task with the parts `fmt`, `lint` and `test`. Run `luna task check` before a commit to check the format, the lints and the tests with one command.

## See also

- [Luna.toml](../reference/toml.md): the keys of `[tasks]`, with their types and rules.
- [The luna command](../reference/cli.md): the flags of `luna task`.
- [Configure a project](config.md): the other settings of `Luna.toml`.
