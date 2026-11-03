---
title: Error codes
order: 50
---

# Error codes

Every message that luna prints has a code, such as `E0201`. The code names the kind of problem, and it stays the same from one version to the next. Look up a code with `luna --explain`. It prints what the code means, an example and the fix:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

The code has a name too, `call-nil` here. `luna --explain` accepts either the code or the name.

## Three kinds of code

- **E** is an error. Luna stops, and the program does not run or does not finish. `E0102` is a syntax error. `E0204` is a call of a field that holds `nil`.
- **W** is a warning that luna gives on its own, for example about the lints of a program at build time. `W0401` is one of them.
- **L** is a lint. Lints come from `luna lint`, which checks your code before it runs. Each lint belongs to a group, and the group sets the default level.

The E codes group by part of luna. `E00` covers files and processes. `E01` covers Lua syntax. `E02` covers runtime errors. `E03` covers modules, `E04` `luna build`, `E05` `@std.embed`, `E06` projects, `E07` the command line, `E08` `luna test` and `E09` `luna fmt`.

## Lint groups and levels

The lint groups are Clippy's, and each has a default level:

| Group | Default level | What it finds |
|---|---|---|
| `correctness` | deny | Code that is wrong. It fails at run time, or it does not do what it says. |
| `suspicious` | warn | Code that is probably wrong. |
| `style` | warn | Code that works but reads badly. |
| `complexity` | warn | Code that is more complicated than it needs to be. |
| `perf` | warn | Code that does more work than it needs to. |
| `pedantic` | allow | Strict rules that are off by default. |
| `annotations` | warn | Wrong or missing LuaLS annotations. |
| `doc` | warn | Documentation problems, such as a link to a name that does not exist. |

A level is one of `allow`, `warn` or `deny`. `deny` makes the lint an error. Change a level in `[lint.levels]` of `Luna.toml`, or on the command line with `-A` (allow), `-W` (warn) and `-D` (deny). The command `luna lint -D warnings` makes every warning an error, which suits a continuous integration job.

## Errors stop a build

`luna build` refuses a program that has an error-level lint. It names the lint and the code, and it builds nothing:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

The `--no-lint` flag builds the program anyway. Use it only when you know the lint does not apply.

## Why codes

A message with a code can be looked up, linked from the documentation and kept stable. A code's text may improve in a later version, but its meaning does not change. To list every code and lint, read the [reference of codes](../reference/codes.md). To list the lints and their levels, run `luna lint --list`.

See also: [Your first program](../start/hello.md), where you read an error and explain it.
