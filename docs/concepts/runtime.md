---
title: Run and build
order: 20
---

# Run and build

`luna run` and a binary from `luna build` run your program on the same Lua 5.1 runtime. The runtime is one C file, `src/runtime/runtime.c`, which both paths use. It fills `arg`, prints a traceback when the program fails and sets the exit code, as the standard `lua` program does. Because both paths share it, a program behaves the same in each.

What differs is where the modules come from, and how errors look.

- **`luna run`** finds modules on disk, in the folder of the script and in its `lib/` folder. It also shows luna's error codes and the source line, as [Your first program](../start/hello.md) shows.
- **A binary** has its modules inside. It never reads a module from disk. It prints the Lua message and the traceback, without luna's code frame. A program that fails in both ways shows:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## What luna build does

`luna build` makes the binary in these steps:

1. It compiles the script to Lua bytecode, inside luna.
2. It finds the `require` calls in the bytecode, not in the text. A comment or a string cannot add a module. It follows each module the same way, so every module the program needs goes in.
3. It compiles the Lua VM and the runtime for the target, once. It keeps the result in a cache. The cache is `LUNA_CACHE_DIR`, or `$XDG_CACHE_HOME/luna`, or `~/.cache/luna`.
4. It writes a C file that holds the bytecode and a table of modules. The C file has no code of its own.
5. It links the cached runtime, the C file and the native `@std` modules that the program uses.

The binary starts without parsing the source. Its bytecode is ready to run.

## Why the binary is small

A binary holds the VM, the runtime, the bytecode and only the `@std` modules the program requires. The C library is linked statically, so the binary needs no interpreter or shared library. The same project gives these sizes:

| Mode | Size in bytes | Use it when |
|---|---|---|
| `-O speed` (the default) | 272,152 | you want the fastest code |
| `-O size` | 235,192 | you ship over a slow link |
| `-O debug` | 1,174,992 | you debug the binary itself |

The sizes come from one project with a `print` and a module. A program that uses more `@std` modules is larger. The build report lists the modules it includes.

## The trade-off

Luna could copy the source into the binary and parse it at startup, as many tools do. Luna compiles it instead, so the startup does less work, and the binary never depends on a source file being present. The cost is that the build needs luna. The binary alone is enough to run the program.

See also: [Projects and roots](roots.md) for how modules are found, and [Targets](targets.md) for the platforms.
