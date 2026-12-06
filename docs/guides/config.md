---
title: Configure a project
order: 70
---

# Configure a project

A project keeps its settings in `Luna.toml`, at its root. Luna reads the file for every command in the project. This guide shows how to set the entry, the output and the targets, and where the other settings are described.

## Set the entry and the output

`[build]` sets the program that `luna build` and `luna run` use. The `entry` is the script, and the `output` is the directory of the binaries:

```toml
[package]
name = "greeter"
version = "0.1.0"

[build]
entry = "src/app.lua"
output = "out"
```

With this file, `luna run` runs `src/app.lua`, and `luna build` writes `out/greeter`. The paths are relative to the project, and they cannot leave it.

## Build for several targets

`targets` lists the targets that `luna build` builds for. Each target gives one binary, named after the package, the operating system and the CPU:

```toml
[build]
targets = ["linux/amd64", "linux/arm64"]
```

Running `luna build` in this project writes two binaries into `dist`:

```text
☾ luna build  greeter 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built greeter 0.1.0 in 0.8 s
  dist/greeter-linux-amd64   266 KB
  dist/greeter-linux-arm64   270 KB
```

The flags of `luna build` override these settings. For example, `luna build -t linux/rv64` builds for one target only. See [Build for another CPU](cross.md).

## Choose the optimization

`optimize` takes `speed` (the default), `size` or `debug`:

```toml
[build]
optimize = "size"
```

See [Make a binary smaller](size.md) for the effect of each value.

## Set the tests

`[test]` sets where `luna test` looks for files, how long each file may run, and how many run at the same time:

```toml
[test]
paths = ["tests"]
timeout = 30
jobs = 4
```

See [Organize and filter tests](tests.md).

## Set the lint, the format and the docs

`[lint]` sets the levels of the lints. `[fmt]` sets the style of `luna fmt`. `[doc]` sets the site that `luna doc` builds. Each has its own guide: [Configure the linter](lint.md), [Format code](format.md) and [Document your code](document.md).

## Check the file

Luna rejects a file with an unknown key or a wrong value before any command runs. The message names the key and its code. For example, a misspelled key gives `E0602`. See [Troubleshooting](../help/troubleshooting.md) and [Luna.toml](../reference/toml.md) for every table and key.

## See also

- [Luna.toml](../reference/toml.md): every table and key, with its type and default.
- [The luna command](../reference/cli.md): the flags that override these settings.
