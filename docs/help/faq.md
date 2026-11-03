---
title: Questions
order: 10
---

# Questions

## What is luna?

Luna is a Lua 5.1 runtime and toolchain in one static executable. `luna run` runs a Lua script. `luna build` turns a program into a static binary that runs on its own, with nothing else installed.

## Do I need to install Lua first?

No. The `luna` executable contains Lua 5.1.5, its standard libraries and the modules of @std. `luna build` puts the same runtime into every binary it makes.

## Do I need a C compiler?

No. Luna contains Clang, LLVM and LLD. It never runs a tool from your system. `luna cc` and `luna c++` are complete compilers built into `luna`.

## Can I download a release?

Not yet. Luna has no prebuilt releases. Build it from source with xmake and Docker, as the README of the repository describes.

## Which systems can luna build for?

Luna builds Linux binaries that use the musl C library, for `linux/amd64`, `linux/arm64` and `linux/rv64`. Windows, macOS and WebAssembly are planned, not available. See [Targets and optimization modes](../reference/targets.md).

## How big is a binary?

A program that calls `print` is 271,672 bytes with the default `-O speed`, about 265 KiB. This version of luna measured it on `linux/amd64`. With `-O size` it is about 230 KiB. See [Make a binary smaller](../guides/size.md).

## Is luna stable?

No. Luna is pre-alpha. Commands, flags and output can change from one version to the next. The features that the README marks as done work and have tests.

## Does luna run my Lua 5.1 code?

Yes. Luna runs Lua 5.1.5, so code written for Lua 5.1 runs in `luna run` and in binaries. Lua 5.1 has no bit operators and no 64-bit integers. [`@std.bit`] and [`@std.int64`] provide them.

## Does luna have a package manager?

No. `luna add` and `luna tidy` are not implemented yet. A project's own modules are Lua files in the project. The standard library, @std, is built in.

## Where does luna keep its cache?

Luna uses `LUNA_CACHE_DIR` when it is set. Otherwise it uses `$XDG_CACHE_HOME/luna`, and then `$HOME/.cache/luna`. See [Environment variables](../reference/environment.md).

## Where do I find the meaning of a message?

Run `luna --explain` with the code in the message, such as `luna --explain E0299`. See [Error and lint codes](../reference/codes.md).
