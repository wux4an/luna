---
title: One binary
order: 10
---

# One binary

Luna is one executable. It holds the Lua 5.1 virtual machine, the standard library, the command line and a complete C and C++ compiler. The compiler is Clang, with LLVM for code generation and LLD for linking. The file is about 257 MiB, and most of that is the compiler.

Luna is built in two layers. The front layer is C and Lua: the VM, the `@std` modules and the commands. The back layer is C++: the compiler, built once from pinned sources. The two layers talk through a small C interface that passes plain argument lists. No C++ type crosses it.

## Why no tools from the host

Luna never calls a program that is installed on your machine. It does not need `cc`, `ld`, `ar` or a `PATH`. You can check this by running the compiler with an empty environment:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

The compiler inside luna plans its work the way Clang does. Each compile step runs luna again, in a mode that compiles one file. The link step runs LLD, which is also inside luna. The compiler never runs any other program.

The alternative is the usual design, where a compiler driver calls the system's `cc`, `ld` and `ar`. That design gives a small executable, and it uses the tools you already have. It also means the output depends on what is installed, and every machine must have the right versions before anything builds. Luna chose the other side. The same sources give the same bytes, whatever the path of the project or the directory you build from.

## The cost

The executable is large. You build it once, from source, with xmake and Docker. After that, it needs nothing else to run: keep it with its `lib/` directory and it works. The first build of a program for a target can take minutes, because luna compiles every standard module the program uses for that target. Later builds reuse the cache.

## The parts of the binary

- **The VM and the commands.** The `luna` command is a Lua program built on `@std.cli`, so its help and errors match the standard library's.
- **The compiler.** `luna cc` and `luna c++` accept Clang's flags. `luna ar`, `ranlib`, `nm`, `objcopy`, `strip` and `readelf` are the LLVM tools with the same arguments.
- **The data.** Target bundles, with the C library and headers for each target, are files beside the executable in `lib/luna/`. Luna finds them from its own location, so a symbolic link to `luna` works too.

See also: [Run and build](runtime.md) for how your program becomes a binary, and [A C compiler inside](../curiosities/compiler.md) for the compiler.
