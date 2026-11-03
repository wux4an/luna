---
title: Organize and filter tests
order: 20
---

# Organize and filter tests

`luna test` finds the test files of a project, runs each one in its own process and prints the results. This guide shows how to name the files, group the tests, run some of them and set the limits.

## Name the test files

Name a test file `test_*.lua` or `*_test.lua`. In a directory, `luna test` finds these files at any depth, except in hidden directories. In a project, it looks in `tests` and `src` by default. The `[test] paths` key of `Luna.toml` changes that list.

A file that you give on the command line runs, whatever its name:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Write a test

A test file requires [`@std.test`] and calls `test` with a name and a function. Inside the function, `test.eq` compares two values, deeply. It fails when they differ.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Running the file prints one line for each test:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Group tests with describe

[`test.describe`] groups tests under a name. The name of each test becomes `group > test`, and the filter uses that full name. A group can contain groups. [`test.before_each`] runs its function before each test of the group, and [`test.after_each`] runs one after each test.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Run one test for each case

[`test.each`] makes one test for each case in a list. A case is a table. Its `name` field names the test. Without a name, the test is named `case 1`, `case 2` and so on.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Skip a test or mark it as todo

[`test.skip`] keeps a test in the file without running it. [`test.todo`] names a test that you still have to write. Both are reported, and neither one fails the run. [`test.only`] runs only the tests marked with it, and it skips the others in the file. Remove `only` before you commit.

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

The failing test in this output is `errors > raises on a number`. Its function does not raise an error, so [`test.raises`] fails. The linter adds its `help:` line because the call passes a number where the function takes a string. The exit code of the run is `1`.

## Run the tests that match a name

`--filter` takes a Lua pattern. luna runs only the tests whose full name matches it. In a pattern, escape the characters `-`, `.` and `(` with `%`.

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Run files in parallel and set a time limit

`-j` sets how many files run at the same time. `--timeout` sets the number of seconds that one file may run. A file that runs longer is stopped, and it fails.

```sh
luna test -j 4 --timeout 10
```

Without these flags, luna uses the `[test]` settings of `Luna.toml`. The defaults are one file per core and 60 seconds. See [Luna.toml](../reference/toml.md).

## Compare a value with a snapshot

[`test.snapshot`] compares a value with the text that an earlier run stored. The first run writes the snapshot next to the test file, in `__snapshots__`. When the output changes on purpose, run `luna test --update-snapshots` to write the changed text.

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Check the examples in the docs

The examples in the doc comments and in the guides run as tests too. In the output above, `src/greet.lua` runs `doc: greet.hello (block 1)`. See [Document your code](document.md).

## What can go wrong

Each problem has a code. Run `luna --explain` with the code for the full text.

| Code | Meaning | What to do |
|---|---|---|
| `E0801` | A test failed: an assertion did not hold, or the test raised an error. | Read the expected and the actual value in the message. |
| `E0802` | A file's process ended with an error or a signal. | Run the file alone with `luna test <file>` and read the error. |
| `E0803` | A file ran past its time limit. | Raise `--timeout`, or make the slow test faster. |
| `E0804` | A file ended before it reported its results, for example after `os.exit`. | Remove the call to `os.exit` from the test. |

Without a file that matches the pattern, `luna test` prints `no tests found` and exits with `0`. See [Troubleshooting](../help/troubleshooting.md).

## See also

- [Benchmark code](bench.md): the benchmarks of `*_bench.lua` files.
- [`@std.test`]: every function of the test module.
