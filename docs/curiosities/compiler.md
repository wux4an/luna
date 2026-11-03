---
title: A C compiler inside
order: 30
---

# A C compiler inside

`luna cc` is a complete C compiler, and `luna c++` is a complete C++ compiler. Both are Clang. The linker is LLD. Both are inside the `luna` executable, so they run with an empty environment and need no `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

The versions are the ones luna was built with:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

The Clang line says `Alpine` because the compiler is built from Alpine Linux's LLVM sources. Luna pins the exact version in `scripts/alpine.lock`.

## How the pieces run

Clang's driver works in two steps. It turns your flags into a list of jobs, and it runs each job. Luna keeps both steps inside itself:

- **The compile jobs** run luna again, with a flag that tells it to compile one file. A compile crash stops only that job, and each job starts with clean global state, as a separate Clang would.
- **The link job** runs LLD, which is also inside luna.

The compiler never runs any program except itself. That is the rule that makes [one binary](../concepts/binary.md) possible: nothing on your machine is called.

## Defaults live in a file

The defaults for each target are in a Clang configuration file, `luna.cfg`, inside the target's bundle. Its path shows in the output of `luna cc --version`. For `x86_64` it sets the sysroot, which holds the C library and its headers. It selects compiler-rt and libunwind as runtime libraries, libc++ as the C++ library, LLD as the linker, and static linking. You can read the file to see exactly what a build uses.

## The other tools

Luna also contains the LLVM tools that go with a compiler, with the same arguments as their original programs:

- `ar` makes static libraries, and `ranlib` indexes them.
- `nm` lists the symbols of an object file.
- `objcopy` and `strip` change object files.
- `readelf` shows the structure of an ELF file, such as `luna readelf -h dist/hello`.

## What a static binary cannot do

A static binary has no dynamic loader, so some sanitizers cannot run in it. Luna refuses them when you ask for them:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

The undefined-behavior sanitizer, `-fsanitize=undefined`, works, and so do coverage and the profiling options.

See also: [Self-hosting](selfhosting.md), where the compiler builds itself.
