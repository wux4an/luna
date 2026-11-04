---
title: Configure the linter
order: 40
---

# Configure the linter

`luna lint` checks Lua code for bugs, mistakes and style. Each finding has a code, a name, a group and a level. The level decides whether the finding is an error, a warning or silent. This guide shows how to read the findings, change their levels and fix what luna can fix.

## Run the linter

Run `luna lint` in a project (a directory with a `Luna.toml`, or inside one) to check its files. Outside a project `luna lint` without paths fails with error `E0612`; name the files or directories to check. Give it a path to check only that file or directory:

```sh
luna lint
luna lint src/typo.lua
```

This file has a misspelled field, `raed` instead of `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

The default output shows the code, the source line and a note with the name and the group:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

The `--format short` option prints one line for each finding. It is useful in editors and in scripts:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Use `luna --explain` with the code or the name to read what the lint means and how to fix it. For example, `luna --explain L1002` and `luna --explain undefined-field` explain the same lint.

## Change the level for one run

Each option takes a code, a name or a group:

- `-A` (allow) silences the lint.
- `-W` (warn) reports it as a warning.
- `-D` (deny) makes it an error.

`-D warnings` makes every warning an error. Use it in CI so that a warning fails the build. This file has an unused local:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

The same file with `-A unused-local` gives no output:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

The exit code of `luna lint` is `1` when there is an error, and `0` otherwise. Warnings do not change the exit code, unless `-D` makes them errors. The default output of the same file shows the warning:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Set the levels in Luna.toml

Set the levels of a project in `[lint.levels]`. A key is a code, a name or a group, and its value is `"allow"`, `"warn"` or `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

The options on the command line win over `Luna.toml`. The groups and their default levels are in [Error and lint codes](../reference/codes.md).

## Silence one line

When a finding is correct for one line, silence it with a comment above the line. Use the lint's name after the colon:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

With the comment, `luna lint` reports nothing for this file:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Fix what luna can fix

`luna lint --fix` applies the fixes that are safe. It then reports what is left. For example, it removes `= nil` from a local that starts without a value, and it turns `not (x == 2)` into `x ~= 2`. Before the fix, the file was:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

After the fix, the file reads:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Stop a build on an error

`luna build` runs the linter before it compiles a program. A finding with the `deny` level stops the build, and the build reports it with code `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Fix the finding, or build with `--no-lint` when you must build the program anyway. The same goes for `luna run` and `luna test`: after a failure, they show the linter's help line, and `--no-lint` turns that off.

## Skip files

Add glob patterns to `exclude` in `[lint]` to skip files and directories. The patterns are relative to the project:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` lists the global names that the project defines. The linter does not report them as undefined.

## What can go wrong

- `luna lint` reports nothing for a file that has a problem: check that the file is inside the paths you give, and that `exclude` does not match it.
- The linter needs a cache directory. Without `HOME`, `LUNA_CACHE_DIR` or `XDG_CACHE_HOME`, it stops with an error. See [Environment variables](../reference/environment.md).
- `LUNA_LINT=off` turns off the checks in `luna build`, `luna run` and `luna test`. `luna lint` still runs.

## See also

- [Error and lint codes](../reference/codes.md): the groups, the codes and their levels.
- [Luna.toml](../reference/toml.md): the `[lint]` table.
- [Format code](format.md): the layout of the code, which the linter also checks.
