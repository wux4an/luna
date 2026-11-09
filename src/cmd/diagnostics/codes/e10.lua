-- E10xx: luna task (internals/specs/luna-task.md) and the [tasks] of Luna.toml.
return {
  {
    code = "E1001",
    name = "unknown-task",
    summary = "`luna task` was given a name that is not a task",
    explain = [===[
`luna task <name>` runs a `[tasks.<name>]` of the project's `Luna.toml`.
The message suggests the closest names; `luna task` alone lists them.

```lua
-- luna task tset
```

```lua
-- luna task test
```
]===],
  },
  {
    code = "E1002",
    name = "task-cycle",
    summary = "tasks that depend on each other in a circle",
    explain = [===[
A task runs after the tasks in its `depends`, so a task cannot, through
any chain of `depends`, wait for itself. The message gives the whole
circle. It is found when `Luna.toml` is loaded, before anything runs.

The same happens at run time when a task starts `luna task` again (a
`luna = ["task", ...]` task, or a script that runs it) and the new run
would reach a task that is already running: `luna task` refuses it, with
the path of the tasks that are running, instead of starting forever.

```lua
-- [tasks.a]
-- depends = ["b"]
-- [tasks.b]
-- depends = ["a"]
```

Break the circle: move what they share to a task of its own.

```lua
-- [tasks.shared]
-- luna = ["fmt"]
-- [tasks.a]
-- depends = ["shared"]
-- [tasks.b]
-- depends = ["shared"]
```
]===],
  },
  {
    code = "E1003",
    name = "task-unknown-depends",
    summary = "a task depends on a name that is not a task",
    explain = [===[
Each name in `depends` must be a `[tasks.<name>]` of the same
`Luna.toml`. A typo is found when the file is loaded, not when the task
runs.

```lua
-- [tasks.check]
-- depends = ["tset"]
-- [tasks.test]
-- luna = ["test"]
```

Use the task's name:

```lua
-- [tasks.check]
-- depends = ["test"]
-- [tasks.test]
-- luna = ["test"]
```
]===],
  },
  {
    code = "E1004",
    name = "task-script-missing",
    summary = "the script of a task does not exist",
    explain = [===[
`script` names a Lua file of the project, relative to the root. It is
looked for when the task is about to run, so an earlier task may create
it; if it is not there then, the run stops.

```lua
-- [tasks.gen]
-- script = "scripts/gen.lua"      -- but there is no scripts/gen.lua
```

Create the file, or fix the path:

```lua
-- [tasks.gen]
-- script = "scripts/generate.lua"
```
]===],
  },
  {
    code = "E1005",
    name = "task-script-and-luna",
    summary = "a task with both `script` and `luna`",
    explain = [===[
A task runs one thing: a Lua file (`script`) or luna itself (`luna`).
To do both, make two tasks and a third one that depends on them.

```lua
-- [tasks.release]
-- script = "scripts/notes.lua"
-- luna = ["build"]
```

```lua
-- [tasks.notes]
-- script = "scripts/notes.lua"
-- [tasks.build]
-- luna = ["build"]
-- [tasks.release]
-- depends = ["notes", "build"]
```
]===],
  },
  {
    code = "E1006",
    name = "task-empty",
    summary = "a task with nothing to run and nothing to depend on",
    explain = [===[
A task has a `script`, a `luna` command, or `depends` (a group). With
none of them it does nothing.

```lua
-- [tasks.check]
-- desc = "Everything"
```

```lua
-- [tasks.check]
-- desc = "Everything"
-- depends = ["fmt", "lint", "test"]
```
]===],
  },
  {
    code = "E1007",
    name = "task-failed",
    summary = "a task ended with a failure: the run stops there",
    explain = [===[
A task failed when its program exited with a code other than 0 or was
killed by a signal. The tasks after it do not run, and `luna task` exits
with the same code (128 + n for signal n). Read the task's own output
above this message.

```lua
-- [tasks.test]
-- luna = ["test"]
-- luna task test      -- a test fails: exit code 1
```

Fix what the task reports, and run it again.

```lua
-- luna task test
```
]===],
  },
  {
    code = "E1008",
    name = "task-name",
    summary = "a task name luna does not accept",
    explain = [===[
A task name is lowercase letters and digits, with `_`, `:` and `-` after
the first character, and at most 64 characters (`db:seed`, `gen-docs`).

```lua
-- [tasks."Gen Docs"]
-- script = "scripts/docs.lua"
```

```lua
-- [tasks.gen-docs]
-- script = "scripts/docs.lua"
```
]===],
  },
}
