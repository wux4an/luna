---
title: Why hello world is small
order: 20
---

# Why hello world is small

A program that prints one line becomes a binary of about 266 KB. That file runs on any x86_64 Linux machine, with nothing else installed. This page shows where the bytes go. [Run and build](../concepts/runtime.md) explains the design behind it.

## The sizes

The project from [Your first project](../start/project.md) builds to these sizes:

| Mode | Bytes |
|---|---|
| `-O speed` (the default) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` saves 36,960 bytes. `-O debug` keeps the code that the other two modes drop, and the debugging information.

## Where the bytes go

`luna readelf -S` lists the sections of a binary. Filter it for the two largest:

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

The `Size` column gives the size in hexadecimal. `03239b` is 205,723 bytes of code, and `00867c` is 34,428 bytes of read-only data.

The code is the Lua virtual machine, and the C functions that it calls: string formatting, memory allocation, and the parts of the C library that Lua uses. Your program adds only its bytecode, which is small. Most of the binary is the same for every Lua program.

## Why nothing else is in it

Four choices keep the binary small:

- **Static linking.** The binary contains its C library. It needs no dynamic loader and no shared library, so the ELF file has no interpreter entry. You can check that with `luna readelf -l dist/hello`, which lists no `INTERP` header.
- **Bytecode.** The program is compiled before the build, and the binary holds only the bytecode, not a parser.
- **Only the standard modules that the program requires.** A program with no `require` of a standard module gets none of them.
- **Size optimization on request.** `-O size` makes the code smaller, at some cost in speed.

## Where the size grows

Each standard module that a program uses adds its code. The [link shortener](../projects/shortener.md) uses HTTP, a database and a random generator, and its binary is 4.4 MB. The difference is the modules, not the program.

See also: [One binary](../concepts/binary.md) for what the `luna` executable itself holds.
