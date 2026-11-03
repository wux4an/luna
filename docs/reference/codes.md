---
title: Error and lint codes
order: 50
---

# Error and lint codes

Every message that luna prints has a code, such as `E0299` or `L1002`. A code keeps its meaning for good. A name, such as `unchecked-result`, names the same thing, and luna accepts it wherever it accepts a code.

## The three kinds

| Prefix | Kind | Meaning |
|---|---|---|
| `E` | Error | Luna stops. |
| `W` | Warning | Luna reports it and goes on. |
| `L` | Lint | Found by the linter of `luna lint`. Its level says whether it is an error, a warning or silent. |

The number has four digits. The first digit groups the codes of one area. For example, `E0201` to `E0299` are the errors of a running program, and `L1000` to `L1054` are the lints of the correctness group.

## Lint levels

A lint has one of three levels: `allow` (silent), `warn` (a warning) or `deny` (an error, which makes `luna lint` exit with `1`). Each group has a default level:

| Group | Default level | What it finds |
|---|---|---|
| `correctness` | `deny` | Code that fails or misbehaves at run time. |
| `suspicious` | `warn` | Code that is probably wrong. |
| `style` | `warn` | Code that works but reads badly. |
| `complexity` | `warn` | Code that can be simpler. |
| `perf` | `warn` | Code that is slow for no reason. |
| `pedantic` | `allow` | Strict checks that most code does not need. |
| `annotations` | `warn` | Mistakes in the `---@` annotations. |
| `doc` | `warn` | Problems in the documentation comments and guides. |

Change a level in the [`[lint.levels]`](toml.md) table, or with `-A`, `-W` and `-D` on the command line. See [Configure the linter](../guides/lint.md).

## Look up a code

Run `luna --explain` with a code or a name. It prints what the code means, an example and the fix:

```sh
luna --explain E0299
```

```text
E0299 error-raised: an error the program raised itself (`error(...)`)

The program called `error(message)` (or a library raised a message luna
has no code for). The message is the program's own: read it, and the
traceback says where it came from.
...

```

The explanation of a lint works the same way. With its name:

```sh
luna --explain unchecked-result
```

```text
L2050 unchecked-result: the `nil, message, code` of an @std function is dropped

@std functions that can fail return `nil, message, code`
(internals/specs/std-conventions.md) instead of raising. Called as a
statement, the failure goes unnoticed. Wrap it in `assert`, or check it.
...
```

To list every lint with its group and its default level, run `luna lint --list`. The complete list of codes, with an example and a fix for each, is in `internals/errors.md` in the repository.

## See also

- [Troubleshooting](../help/troubleshooting.md): the messages you are most likely to see, and what to do about them.
- [The luna command](cli.md): the flags of `luna lint` and `luna --explain`.
