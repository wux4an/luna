---
title: The standard library
order: 40
---

# The standard library

`@std` is the standard library of luna. It has modules for files, processes, text and data formats, time, networking, HTTP, databases, concurrency, cryptography and command-line programs. You load a module with `require("@std.json")`. The alias `std.json` loads the same table, so both names work.

Three decisions shape the library, and the rest of this page explains them.

## One error convention

A function that can fail for a normal reason returns three values: `nil`, a message for people, and a code for programs. The code is a short string that never changes meaning. Your program branches on the code, and it shows the message to you or to the person who runs it:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

The codes that modules return come from one list. The most common ones are these:

| Code | Meaning |
|---|---|
| `not_found` | A file, a directory, a program or a process does not exist. |
| `exists` | The thing you asked to create is already there. |
| `permission` | The system does not allow the operation. |
| `invalid` | The input is malformed, for example a JSON text or a date. |
| `timeout` | A time limit was reached. |
| `limit` | Input or output went past a limit that the function enforces. |
| `closed` | The input ended before the function had what it needed. |
| `io` | Any other error from the system. |

A wrong argument is a bug in your program, not a condition to handle. A function with a wrong argument, such as a number where a path belongs, raises an error at the call. The error names the caller's line.

Iterators follow the same rule. An iterator that cannot return `nil` without ending its loop yields the error as an item. Each module says how its iterators report errors.

## Every module documents its functions with examples

Each function in `@std` has a reference entry with an example, and each example runs as a test. The tests check the documentation as well as the code: when an example stops being true, its test fails. Read one entry in the terminal with `luna doc @std.json.decode`.

## Only what you use goes in a binary

A binary contains the standard modules that its program requires, and no others. Luna lists them in its build report, as [A todo command](../projects/todo.md) shows. A module brings the modules it depends on with it, so the report can list more than the program names.

Some modules are mixed: a Lua API over a native core written in C. You see only the Lua API. The C core is linked in when a module needs it, and it is compiled for each target.

## Why one convention

Every module fails in the same way, so you learn the convention once. The alternative is that each module invents its own errors, with exceptions in some places and `nil` in others. Then you read the source of each module to know what can happen. With one convention, `assert` turns any failure into an error when you do not want to handle it, as [Errors](../tour/errors.md) shows.

See also: [Error codes](errors.md) for the codes that luna prints, and the [standard library](../std/index.md) for every module.
