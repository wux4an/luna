---
title: Build for another CPU
order: 80
---

# Build for another CPU

`luna build` builds a binary for the machine it runs on, unless you ask for another target. Pass `-t` with the target to build for a different CPU. This guide builds a program for 64-bit Arm Linux on an x86 machine, and checks the result.

## Build for another target

Give `-t` the target, and `-o` the name of the binary:

```sh
luna build hello.lua -t linux/arm64 -o hello-arm64
```

The targets are `linux/amd64`, `linux/arm64`, `linux/rv64`, `windows/amd64`, `macos/arm64` and `macos/amd64`. Each one also has a short form, such as `arm64` or `rv64`. See [Targets and optimization modes](../reference/targets.md) for every spelling.

## Check the CPU of the binary

`luna readelf` shows the header of an ELF file, the format of Linux binaries. Its `Machine` line names the CPU:

```sh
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
  Entry point address:               0x21dcc0
  Start of program headers:          64 (bytes into file)
  Start of section headers:          275152 (bytes into file)
```

The `Machine` line says `AArch64`, the name of 64-bit Arm. Run the binary on a 64-bit Arm Linux machine. On an x86 machine, `qemu-aarch64` runs the binary too.

## Build for several targets

Several `-t` options build several binaries. Without `-o`, each binary is named after the program, the operating system and the CPU. In a project, the binaries go to the `output` directory of `[build]`. See [Configure a project](config.md).

```sh
luna build hello.lua -t linux/amd64 -t linux/arm64
```

## What can go wrong

- `error[E0403]` means that the target is not supported yet. WebAssembly, FreeBSD and the 32-bit CPUs are not built yet. See [Troubleshooting](../help/troubleshooting.md).
- `error[E0408]` means that `-o` was given with several targets. Remove `-o`, or build each target on its own.

## See also

- [Compile C with luna cc](native.md): the C compiler builds for the same targets.
- [Make a binary smaller](size.md): the optimization modes.
