---
title: Small facts
order: 50
---

# Small facts

These facts are small, and each one is true of luna today. They are collected here so that you can find them when you need them.

## The version

`luna --version` prints `luna 0.1.0 creciente (3f9c2a1)`: the version being worked towards, `creciente` (waxing, like the moon) for a build of a commit that is not a release, and the commit. A release prints only `luna 0.1.0 (3f9c2a1)`. `luna version` prints the same line, and `luna version --verbose` every field: the commit, the Lua and LLVM versions, the target and the backend API (the interface between luna's two layers).

## Names of the tools

A symbolic link named `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` or `readelf` makes luna act as that tool. The link is enough. Luna finds its own files from its real location, so the link can live in any folder:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Shell completion

`luna completion bash`, `luna completion zsh` and `luna completion fish` print a completion script for each shell. Write it to the place where your shell looks for completions, and the shell completes luna's commands and flags.

## Languages

Luna's help and its messages follow the `LUNA_LANG` variable. The value `es` gives Spanish, and `fr`, `it`, `pt`, `ro` and `ca` are available too. The version line is not translated:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Explanations take names as well as codes

`luna --explain` accepts an error code, such as `E0201`, and it accepts the name of the code, such as `call-nil`. Both give the same explanation.

## The script's arguments

In a script, `arg[0]` is the name you typed, and `arg[1]` and the rest are the arguments. The same values come through `...` in the main chunk. A script run as `luna run digest.lua access.log` sees `digest.lua` as `arg[0]` and `access.log` as `arg[1]`.

## Examples in comments are tests

`luna test` runs the examples in the doc comments of your modules too. A comment that shows `greet.hello("Luna") --> "Hello, Luna!"` is checked on every run. [Your first project](../start/project.md) shows one of them as a passing test.

## Lua 5.1 names that still exist

`unpack` is a global function in luna, as in Lua 5.1, and `table.unpack` is not. The deprecated functions `table.getn` and `math.mod` still exist. In your code, write `#` for `table.getn`, and `math.fmod` for `math.mod`.

## The executable is large on purpose

The `luna` file is about 257 MiB, because the compiler is inside it. [One binary](../concepts/binary.md) explains that choice.

See also: [Lua 5.1 traps](../tour/gotchas.md) for the differences that matter most.
