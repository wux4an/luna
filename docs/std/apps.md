---
title: Building programs
order: 110
---

# Building programs

These modules help you build complete programs: their command lines, their output, their translations, their tests, their benchmarks and their files.

| Module | What it is for |
|---|---|
| [`@std.cli`] | Command-line programs with flags, commands, help and prompts. |
| [`@std.log`] | Logs with levels and fields, as text or JSON. |
| [`@std.color`] | Colors and styles for terminal output. |
| [`@std.tty`] | Terminals: the cursor, the screen size and the keys that a person presses. |
| [`@std.i18n`] | Translated messages, with the plural forms of each language. |
| [`@std.test`] | Tests with groups, cases, snapshots, spies and fake time. |
| [`@std.bench`] | Benchmarks that report the time and the rate of each function. |
| [`@std.embed`] | Files that `luna build` puts inside a binary. |
| [`@std.cc`] | Run luna's C and C++ compilers from a script under `luna run`. |

## See also

- [Write a command-line app](../guides/commands.md): `@std.cli` in practice.
- [Organize and filter tests](../guides/tests.md): `@std.test` in practice.
- [Translate a program](../guides/translate.md): `@std.i18n` in practice.
