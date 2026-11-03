---
title: Compile C with luna cc
order: 110
---

# Compile C with luna cc

`luna cc` is a complete C compiler, built into `luna`. It needs no compiler on the machine, and it compiles for the same targets as `luna build`. `luna c++` compiles C++ in the same way. This guide compiles a small C program and runs it.

## Compile a program

Write the C program in a file, and pass it to `luna cc` with `-o`:

```c
#include <stdio.h>

int main(void) {
  printf("Hello from C\n");
  return 0;
}
```

```sh
luna cc hello.c -o hello
./hello
```

The compiler prints nothing when it succeeds. The program prints:

```text
Hello from C
```

## Compile for another CPU

Pass `--target` with a triple to compile for another CPU. The triple is `aarch64-unknown-linux-musl` for 64-bit Arm, and `x86_64-unknown-linux-musl` for 64-bit x86. The `readelf` tool of luna checks the result:

```sh
luna cc --target=aarch64-unknown-linux-musl hello.c -o hello-arm64
luna readelf -h hello-arm64
```

```text
ELF Header:
  Magic:   7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00
  Class:                             ELF64
  Data:                              2's complement, little endian
  Version:                           1 (current)
  OS/ABI:                            UNIX - System V
  ABI Version:                       0
  Type:                              EXEC (Executable file)
  Machine:                           AArch64
  Version:                           0x1
  Entry point address:               0x2111c0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          171736 (bytes into file)
```

## Use the tools of the toolchain

The tools that a C toolchain needs are built into `luna` with the same arguments as their LLVM and binutils counterparts. They are `ar`, `ranlib`, `objcopy`, `strip`, `nm` and `readelf`. For example, `luna ar rcs libhello.a hello.o` makes a static library. Run `luna --help` to see them all.

## Run the compiler from a script

[`@std.cc`] runs the same compiler from a script. It works under `luna run` only, not in a binary that `luna build` makes.

## What can go wrong

- A compile error prints the compiler's message and the command exits with `1`. Read the first error: the later ones often follow from it.
- A target that luna does not build yet is refused. See [Targets and optimization modes](../reference/targets.md).

## See also

- [Build for another CPU](cross.md): the same targets for Lua programs.
- [The luna command](../reference/cli.md): the drop-in tools and their flags.
