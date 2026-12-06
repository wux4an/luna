---
title: Targets
order: 80
---

# Targets

A target is the platform that a binary runs on. You name it with `-t`, in the form `os/arch`: `linux/amd64`, `linux/arm64` or `linux/rv64`. Luna translates each name into the triple that its compiler uses. `amd64` means `x86_64`, `arm64` means `aarch64` and `rv64` means `riscv64`. A name without the OS, such as `-t arm64`, means Linux.

| Target | Triple | CPU |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | 64-bit Intel and AMD |
| `linux/arm64` | `aarch64-linux-musl` | 64-bit ARM |
| `linux/rv64` | `riscv64-linux-musl` | 64-bit RISC-V |

Windows, macOS and WebAssembly are planned. Naming one now fails with an error. For macOS, the error is `E0403: macos/arm64: operating system not supported yet`.

## Static Linux binaries

Every Linux target uses musl, a small C library, and every binary is static. A binary carries its own C library, so it needs no `libc.so` and no dynamic loader on the machine where it runs. The alternative, linking to the system's C library, works only on machines with a matching version. Luna chose static binaries so that a binary built once runs on any Linux machine of its CPU.

## One bundle per target

A target needs its bundle: the C library, its headers and the runtime libraries for that CPU. The bundle for `x86_64` comes with the default build. For the others, build the bundle once. [Install luna](../start/install.md) lists the commands.

Luna accepts only 64-bit little-endian targets. Lua 5.1 bytecode depends on the size of its numbers and on the byte order, so the three Linux targets are the ones that match.

## Reproducible binaries

Luna gives the same bytes for the same sources. The file names inside a binary are relative to the project root, and no timestamp or build path goes into it. Build a copy of a project in another folder, and compare the two binaries:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

Reproducible binaries let you check what you ship. Build the project yourself, and compare the bytes with the file you received.

## Several targets at once

Give `-t` more than once to build for several targets in one command. Each binary takes its name from the target:

```sh
luna build -t linux/amd64 -t linux/arm64
```

```text
☾ luna build  hello 0.1.0 · speed · 2 targets
  ✓ resolve linux/amd64  lua: src/main.lua + 1 module
  ✓ compile linux/amd64  3 objects
  ✓ link linux/amd64     266 KB
  ✓ resolve linux/arm64  lua: src/main.lua + 1 module
  ✓ compile linux/arm64  3 objects
  ✓ link linux/arm64     270 KB
● built hello 0.1.0 in 0.7 s
  dist/hello-linux-amd64   266 KB
  dist/hello-linux-arm64   270 KB
```

With `-o`, you can name one target only, because one file cannot hold several programs. The command then stops with an error. [Your first project](../start/project.md) builds one target at a time.

## Sizes differ by CPU

The same small project builds to different sizes for each target. Measured here with the default `-O speed` mode, the project from [Your first project](../start/project.md) gives 266 KB for `linux/amd64`, 270 KB for `linux/arm64` and 221 KB for `linux/rv64`. The `-O` modes change the size on every target, as [Run and build](runtime.md) shows.

See also: [Install luna](../start/install.md) for the target bundles, and the [reference of targets](../reference/targets.md) for the table of `-O` modes.
