---
title: Glossary
order: 40
---

# Glossary

The words luna uses, with their meaning in luna's documentation.

| Term | Meaning |
|---|---|
| binary | An executable that `luna build` makes. It runs one program, with the Lua runtime inside. |
| bytecode | The compiled form of a Lua file, which luna runs and stores in each binary. |
| cache | The directory where `luna build` keeps the compiled runtime and @std modules. See [Environment variables](../reference/environment.md). |
| chunk | A piece of Lua code that is loaded and run as one unit. |
| code | The identifier that luna prints with each message, such as `E0299` or `L1002`. See [Error and lint codes](../reference/codes.md). |
| doctest | An example in a doc comment or a guide, which luna runs as a test. |
| entry | The script that `luna run` starts, or that `luna build` turns into a binary. |
| error convention | The way a function of `@std` reports a failure: it returns `nil`, a message and a code. |
| guide | A page of the documentation site, written in Markdown in the `docs/` directory. |
| item | A function, a value, a type or a method documented by `luna doc`. |
| level | How strict a lint is: `allow` is silent, `warn` is a warning and `deny` is an error. |
| lint | A check that `luna lint` makes on Lua code. |
| LuaLS | The Lua language server that luna runs for its lint, format, documentation and editor support. It comes with luna. |
| module | A Lua file that `require` loads, or a standard module of `@std`. |
| mixed module | An @std module with a Lua API over a native core. The core does the work that Lua cannot do well. |
| project | A directory with a `Luna.toml` file. |
| root | The directory of a project: the nearest directory with `Luna.toml`. Module names are relative to it. |
| script | A Lua file that `luna run` runs. |
| static binary | An executable that needs no shared library on the machine where it runs. Luna builds them with the musl C library. |
| target | The operating system and CPU that a binary is built for, such as `linux/arm64`. See [Targets and optimization modes](../reference/targets.md). |
| task | A unit of work that [`@std.async`] runs while other tasks wait. |
| triple | A target written as `cpu-vendor-os-environment`, such as `aarch64-unknown-linux-musl`. |
