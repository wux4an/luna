---
title: Targets and optimization modes
order: 40
---

# Targets and optimization modes

A target is the operating system and the CPU that a binary runs on. `luna build` builds for the host by default. The `-t` flag, or `targets` in `[build]`, asks for others. The `-O` flag picks what the binary is optimized for.

## Supported targets

Luna builds static executables for Linux with the musl C library. Three CPUs work today:

| You write | Triple | CPU |
|---|---|---|
| `linux/amd64`, `amd64`, `x86_64`, `x86_64-linux-musl` | `x86_64-unknown-linux-musl` | 64-bit x86 |
| `linux/arm64`, `arm64`, `aarch64`, `aarch64-linux-musl` | `aarch64-unknown-linux-musl` | 64-bit Arm |
| `linux/rv64`, `rv64`, `riscv64`, `riscv64-linux-musl` | `riscv64-unknown-linux-musl` | 64-bit RISC-V |
| `windows/amd64`, `x86_64-windows-gnu` | `x86_64-unknown-windows-gnu` | Windows, 64-bit x86 (mingw-w64, the UCRT) |
| `macos/arm64`, `aarch64-macos` | `aarch64-apple-darwin` | macOS, 64-bit Arm |
| `macos/amd64`, `x86_64-macos` | `x86_64-apple-darwin` | macOS, 64-bit x86 |

Each form names the same target. The first form, `os/arch`, is the one to use. A bare CPU name such as `arm64` means Linux. The triples `aarch64-linux-musl` and `x86_64-unknown-linux-musl` are also accepted; any other environment than `musl` is refused.

Windows and macOS programs are built from Linux. Not every `@std` module runs there yet: a program that requires one that does not is refused with `E0413`, and `internals/specs/release-pipeline.md` lists them. The Windows binary is static over the UCRT; the macOS one is dynamic only over libSystem.

## Targets that luna refuses

Luna refuses a target it does not build yet with an error code. The codes are described in [Error and lint codes](codes.md).

| You write | Result |
|---|---|
| `wasm`, `wasi`, `freebsd`, `windows/arm64` | `E0403`: the operating system is not supported yet. |
| `linux/arm`, `linux/x86` | `E0403`: the Lua bytecode format differs from the host's (32 bits). |

Luna writes Lua 5.1 bytecode, and its size and byte order must match the target's. The three targets above share the host's 64-bit little-endian format, so the same bytecode runs on all of them.

## Optimization modes

The `-O` flag, or `optimize` in `[build]`, takes one of three values. The default is `speed`.

| Mode | C compiler flags | Binary |
|---|---|---|
| `speed` | `-O2`, `-ffunction-sections -fdata-sections` | Fastest. Unused code is removed and the symbols are stripped. |
| `size` | `-Os`, `-ffunction-sections -fdata-sections` | Smallest. Unused code is removed and the symbols are stripped. |
| `debug` | `-O0 -g` | Keeps everything, including the debug information. Nothing is removed. |

No mode removes the line information of the Lua code, so a traceback still shows the file and the line.

## Sizes of a hello world

Measured with this version of luna on `linux/amd64`, a program that calls `print` is about 265 KiB with `-O speed`, about 230 KiB with `-O size` and about 1.1 MiB with `-O debug`. The sizes change with the version of luna. See [Make a binary smaller](../guides/size.md).

## See also

- [Build for another CPU](../guides/cross.md): building for `linux/arm64` on another machine.
- [Luna.toml](toml.md): the `[build]` table.
