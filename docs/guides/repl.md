---
title: Try code in the REPL
order: 5
---

# Try code in the REPL

The REPL is where you type Lua and see its results at once. Use it to try an idea, to explore an [`@std.fs`] function, or to load the modules of your project and call them. `luna -e` and `luna -` run code that is not in a file.

## Start it

Run `luna repl`. Run `luna` alone in a terminal and you get the same thing.

```sh
luna repl
```

On a terminal with colours, luna greets you with a plaque, and the moon of the day is in its frame. A narrow terminal, or one without colours, gets one line. `luna repl -q` starts with no welcome and ends with no goodbye.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Reads a whole file and returns its contents as bytes.
```

## Type code

- **An expression shows its value.** `x = 1` prints nothing, and `x` prints `1`. Several values are separated by tabs, as `print` separates them.
- **A statement that is not finished continues on the next line.** The `…` prompt is indented by the blocks that are open. Press `Alt-Enter` to add a line to an input that is already whole. An empty line after an open input runs it, and the error shows.
- **A top-level `local` lives on.** `local fs = require("@std.fs")` on one line, `fs.read` on the next. It differs from Lua in one way: a name declared again (`local x = 1`, later `local x = 2`) is one variable, so a function that used the first `x` sees the second.
- **`_` holds the last result.** `_1`, `_2` and the rest hold each of its values.
- **A list of records is a table** when it fits the terminal.
- **An error is shown as luna shows every error**, with its code and the traceback of your code only. The session goes on.

Ctrl-C clears the input; on an empty input it quits the REPL, as Ctrl-D does. While code runs, it stops the code and prints `interrupted`; whatever ran before stays. Code stuck inside one C function never reaches a place where luna can stop it: press Ctrl-C twice within a second and the REPL ends.

## Keys

| Key | Does |
|---|---|
| Arrows, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | move by character, line start and end, word |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | cut a word, to the start, to the end, and paste |
| `Up`, `Down` | walk the history by what you typed so far |
| `Ctrl-R` | search the history |
| `Tab` | complete a name |
| `Ctrl-L` | clear the screen |
| `Ctrl-C` | clear the input; on an empty input, quit |
| `Ctrl-D` | quit, on an empty input |

The history is kept in `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), readable by you alone. An input that starts with a space is not kept.

## Complete names

`Tab` completes what is really there: the names of your session, the fields of a value (`string.fo` becomes `string.format`), and, inside `require("…")`, the modules of [`@std`] and of your project. luna reads names without calling any function of yours.

One candidate is inserted. With several, luna inserts what they share and shows a menu under the line. `Tab` and the arrows move in it, `Enter` takes the name and `Escape` closes it. The menu says what the selected name is and, when luna knows it, its summary.

Inside a call of a documented function, a dim hint after the line shows its signature: `fs.read(` shows `@std.fs.read(path)`. The documentation is built in the background the first time you ask for it, so the prompt never waits.

## Commands

A line that starts with `:` is a command for the REPL.

| Command | Does |
|---|---|
| `:help` | the keys and the commands |
| `:doc <name>` | the documentation of a name, as `luna doc` shows it: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <file>` | run a file in the session: its globals become the session's, its locals stay its own |
| `:reload [module]` | forget a module, or every module of the project that is loaded, so that the next `require` runs it again |
| `:reset` | start again with a new session |
| `:clear` | clear the screen |
| `:quit` | quit |

## Tasks

A task that [`@std.async`] started keeps running while you type, and what it prints appears above the prompt. An expression whose value is a task is waited, and its results are printed:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Assign the task to keep it without waiting: `t = async.spawn(…)`.

## In a project

Started inside a project (a directory with a `Luna.toml`, or below one), the REPL finds the modules as `luna run` does: the directory of the entry, its `lib/`, the libraries of `Luna.lock`, and the modules that `build.lua` generates. The entry itself is not run.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

After you change a file, `:reload` runs it again on the next `require`. A project that builds C modules with `build.lua` gets a warning: luna loads no shared object, so those modules cannot be required in the REPL. Run the code in a program that links them, with `luna run` or `luna test`.

## On a pipe

When its input is not a terminal, `luna repl` reads one entry at a time and writes the results with no colours, no editing and no prompt. This is how scripts and agents use it:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

It ends with status 0, or 1 when the last entry failed.

A first line that starts with `#!` is skipped. An expression whose value is a task is waited, and a task that never ends keeps the session waiting: assign it (`t = async.spawn(…)`) to leave it running, or give each entry a time limit with `luna repl --timeout 5`. What an entry prints is written before the next one is read.

## Run code without a file

`luna -e` runs the code that follows it, like Python's `-c`. The arguments after it are in `arg` and `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` runs the program that it reads from standard input:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` does the same, and takes the flags of `luna run`.

Both run as `luna run` runs a file: the same modules, the same exit codes, and tasks of [`@std.async`] are waited at the end. They do not run `build.lua`.

## Run code in a box

The REPL runs your code in a box of [`@std.sandbox`], and your own programs can do the same. A box is a Lua state of its own, with its globals, its modules and its memory, and it can be limited in time and in instructions:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

A limit is checked between instructions. One long call of a C function, such as a Lua pattern that backtracks without end, is reached only when it returns.
