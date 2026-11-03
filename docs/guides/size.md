---
title: Make a binary smaller
order: 90
---

# Make a binary smaller

A binary contains the Lua runtime, the modules that the program loads and the modules of `@std` that it requires. This guide shows how to make the binary smaller, and what makes it bigger.

## Optimize for size

Pass `-O size` to `luna build`. It optimizes the C code for size and removes the code that the binary does not use:

```sh
luna build app.lua -O size
```

The default, `-O speed`, makes a binary that runs faster and is a little bigger. `-O debug` keeps everything, and it is the largest. See [Targets and optimization modes](../reference/targets.md).

## Compare the sizes

These sizes come from this version of luna, built for `linux/amd64`. A program that prints one line, and programs that require one module of `@std`:

| Program | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271,672 bytes | 234,712 bytes |
| requires `@std.json` | 308,312 bytes | 266,296 bytes |
| requires `@std.markdown` | 783,672 bytes | 694,808 bytes |
| requires `@std.regex` | 973,240 bytes | 796,856 bytes |

The sizes change between versions of luna. Measure your own program with `ls -l` after each build.

## Require only what you use

Luna links a standard module only when the program requires it by a literal name, such as `require("@std.regex")`. A module that the program never requires adds nothing to the binary. A module with a large library, such as [`@std.regex`] or [`@std.markdown`], adds the most. If you need only one function, consider a module with less code.

## Keep the debug information out

`-O speed` and `-O size` remove the symbols and the unused functions. The line numbers of the Lua code stay, so a traceback still names the lines. Use `-O debug` only when you need the debug information of the C code.

## What can go wrong

- `-O size` makes a binary that is not faster. Use `-O speed` when the program does heavy work, and measure both.
- A module that the program requires through a variable is not found by `luna build`, so it is not linked. Use a literal name in `require`.

## See also

- [Targets and optimization modes](../reference/targets.md): what each mode changes.
- [Ship files inside the binary](embed.md): the files that go into a binary.
