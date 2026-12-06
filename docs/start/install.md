---
title: Install luna
order: 10
---

# Install luna

By the end you have a `luna` executable and `luna --version` prints its version. Luna has no release yet, so you build it from source on x86_64 Linux.

You need two programs on your machine:

- **xmake**, the build tool. Install it from [xmake.io](https://xmake.io).
- **Docker**. The build runs an Alpine Linux container that builds luna's compiler.

You need nothing else. The build does not use a compiler from your system.

1. Clone the repository and enter it.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Build luna.

   ```sh
   xmake
   ```

   The first build takes a long time, because it builds LLVM and Clang inside the container. Later builds reuse that work.

3. Check the version.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

## Where the executable goes

`xmake` writes the executable to `./luna`, in the repository root. The executable is about 257 MiB, because the compiler is inside it.

Luna finds its files in a `lib/luna/` directory. It looks next to the executable and in the three directories above it. Keep `lib/` next to `luna`, and do not move the executable alone.

To run `luna` from anywhere, link it into a directory on your `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna" ~/.local/bin/luna
luna --version
```

A symbolic link works, because luna finds the directory of the program it really runs.

## Targets

The default build includes the bundle for x86_64 Linux only. To build programs for another Linux target, build its bundle too:

```sh
xmake bundle aarch64   # programs for linux/arm64
xmake bundle riscv64   # programs for linux/rv64
```

Each bundle holds the C library, its headers and the runtime libraries for one target. You need the bundle before you build for its target.

## Run the tests (optional)

`xmake smoke` runs every test. The tests run with an empty environment, so they show that luna needs nothing from your system. The run takes a while.

Next: [Your first program](hello.md).
