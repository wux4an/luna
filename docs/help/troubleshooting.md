---
title: Troubleshooting
order: 20
---

# Troubleshooting

Each section starts with the text luna prints, copied from a real run. Then it gives the cause and the fix. Luna's own messages follow `LUNA_LANG`, and the codes stay the same. The messages below are in English.

## Unknown command or flag

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Cause: the command name is not one that luna has. When luna finds a close one, it suggests it.

Fix: read the commands with `luna --help`, and the flags of one command with `luna <command> --help`. The exit code is `2`.

## A script is not found

```text
luna: cannot open missing.lua: No such file or directory
```

Cause: the path is wrong. A relative path starts at the current directory.

Fix: check the path, or run the command from the directory that holds the script.

## A module is not found

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Cause: `require("helper")` looks for `helper.lua` next to the entry script, and then in its `lib/` directory. The message lists the places it searched.

Fix: move `helper.lua` next to the entry script, or into `lib/`. Or change the name in the `require`. Modules of `@std` are named `@std.<name>`, as in `require("@std.fs")`.

## A field is nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Cause: `fs.raed` is not a field of the module. The name is misspelled. The linter found the field and says so in the `help:` line.

Fix: check the spelling against the reference of the module. For example, `fs.read` reads a file. The `help:` line appears only when luna can run the linter. It needs `HOME` or `LUNA_CACHE_DIR` to be set, and `LUNA_LINT` must not be `off`.

## A string is not closed

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Cause: the string starts with `"` and no `"` closes it on that line.

Fix: close the string. For text that spans lines, use a long string, which starts with `[[` and ends with `]]`.

## Luna.toml is rejected

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Cause: a package name uses lowercase letters, digits, `_` and `-`, and it starts with a letter. The name `Hello` breaks the rule.

Fix: write `name = "hello"`. A project without a `[package]` table fails with `Luna.toml: package: required table` and code `E0603`. Every key and its allowed values are in [Luna.toml](../reference/toml.md).

## A target is refused

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Cause: luna builds Linux binaries only. Windows, macOS and WebAssembly are planned.

Fix: build for one of the targets in [Targets and optimization modes](../reference/targets.md).

## One output file for several targets

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Cause: `-o` names one file. Several targets need one file each.

Fix: remove `-o`, or run `luna build` once for each target with its own `-o`.

## Nowhere to put the cache

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Cause: `luna build` keeps its cache in a directory. It uses `LUNA_CACHE_DIR`, then `XDG_CACHE_HOME`, then `HOME`. None of them is set in an empty environment, such as `env -i`.

Fix: set `HOME`, or set `LUNA_CACHE_DIR` to a directory that you can write to. See [Environment variables](../reference/environment.md).

## No tests found

```text
no tests found
```

Cause: no file in the directory is named `test_*.lua` or `*_test.lua`. Luna exits with `0` in this case, so a check in a script does not fail.

Fix: name the test files `*_test.lua`, or give a file to `luna test` directly: `luna test tests/greet_test.lua`.

## A test file does not exist

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Cause: the path given to `luna test` does not exist.

Fix: check the path. A relative path starts at the current directory.

## A test fails

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Cause: an assertion did not hold, or the test raised an error. The line is the one of the assertion. The message says what was expected and what came.

Fix: fix the code, or the expected value if the expectation is wrong. The code `E0801` is explained by `luna --explain E0801`.

## The formatter would change a file

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Cause: `luna fmt --check` compares each file with its formatted text. It names the files that differ and exits with `1`.

Fix: run `luna fmt` without `--check`, which writes the formatted text. Then run `luna fmt --check` again.

## Runtime error with a traceback

A failing script prints the error with its code, then a traceback. The traceback lists the lines that were running, the last one first. See [Error and lint codes](../reference/codes.md) for the code.

## See also

- [The luna command](../reference/cli.md): every command and flag.
- [Error and lint codes](../reference/codes.md): what each code means.
