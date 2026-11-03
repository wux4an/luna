---
title: luna builds luna
order: 10
---

# luna builds luna

Luna is written in Lua and C, and it contains a C and C++ compiler. So luna can build itself. This page explains how the chain works, and why luna checks it on every bootstrap.

## Three generations

The first luna needs a compiler, and luna cannot compile itself before it exists. So the chain starts from outside, and each generation builds the next one.

1. **Generation 0** is built in a Docker container with Alpine Linux. The container builds the linker LLD and the parts of the backend that luna links. Then it builds a compiler-only `luna`, which has no Lua in it. This is the only step that uses a compiler that luna itself did not build.
2. **Generation 1** is built by xmake. It compiles the whole of luna, the Lua code and the `@std` modules, with generation 0. The result is `./luna`, the executable you use.
3. **Generations 2 and 3** are built by luna. `./luna` builds generation 2 from the same sources, and generation 2 builds generation 3.

## The bootstrap check

`xmake bootstrap` runs steps two and three without Docker and without any tool from your system. It builds generation 2 from `./luna`, then generation 3 from generation 2. It compares the two files with their SHA-256 hashes:

- If they differ, the build fails with `self-hosting NOT reproducible: gen 2 != gen 3`.
- If they match, it prints `fixed point: gen 2 == gen 3 byte for byte`. Then it runs the quick tests with generation 3, so the tests check the compiler that the chain produced.

The name *fixed point* comes from mathematics. A compiler is at a fixed point when compiling itself gives the same compiler again.

## Why the check matters

If the compiler had a bug that changed its own output, generation 2 and generation 3 would differ, and the check would catch it. When they match, the chain shows two things. Luna can build itself with nothing from outside, and its output depends only on its sources and flags.

## The alternative

Luna could ship a prebuilt compiler and build from it. That is faster, but the first compiler would be a file nobody can check. Luna builds generation 0 from pinned sources instead, so each version of the chain is one that you can rebuild.

See also: [A C compiler inside](compiler.md) for what the compiler contains, and [One binary](../concepts/binary.md) for why the binary is large.
