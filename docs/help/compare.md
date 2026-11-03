---
title: luna and other tools
order: 30
---

# luna and other tools

This page compares luna with the tools people most often consider for the same work. Each section says what the other tool does well, when luna is the better choice, and when it is not.

## Stock Lua and LuaRocks

Stock Lua 5.1 is a small interpreter. LuaRocks installs libraries that others have published. Luna runs Lua 5.1.5, so code written for stock Lua runs in `luna run`. Luna adds the standard modules of `@std` for files, networks, databases, text and more. It also builds binaries, and it includes a linter, a formatter and a documentation tool.

Choose luna when you want one executable that does all of this, and a binary as the result. Choose stock Lua with LuaRocks when you need a library that only LuaRocks has. Luna has no package manager yet: `luna add` is not implemented.

## LuaJIT

LuaJIT implements Lua 5.1 with a just-in-time compiler and a foreign function interface (FFI) for calling C libraries. Luna has no JIT. It runs the standard Lua 5.1 interpreter, and it has no FFI.

Choose LuaJIT when a program spends its time in tight numeric loops, or when it calls C libraries through the FFI. Choose luna when you want one static binary with the standard library, a compiler and the other tools of this site.

## Deno and Bun

Deno and Bun run JavaScript and TypeScript. Each has a large standard library and a package ecosystem, and each can make a single executable from a program.

Choose Deno or Bun when your team writes JavaScript or TypeScript, or when you need packages from npm. Choose luna when your code is Lua, or when you want a static binary that does not need a host compiler.

## Go

Go compiles to static binaries. It has static types, a large standard library and concurrency built into the language.

Choose Go when a program needs static types, or when you want a mature ecosystem and a team that already knows Go. Choose luna when the code is Lua, when users or operators should change the scripts without a rebuild, or when your team knows Lua.

## When not to use luna

Use another tool when one of these is true:

- You need a binary for Windows, macOS or WebAssembly. Luna does not build them yet.
- You need a stable release. Luna is pre-alpha, and its commands and output can change.
- You need a library that exists only in LuaRocks or only with LuaJIT.

## See also

- [Questions](faq.md): short answers about what luna is and what it is not.
- [Targets and optimization modes](../reference/targets.md): the targets that luna builds today.
