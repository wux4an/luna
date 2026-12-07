---
title: Install luna
order: 10
---

# Install luna

By the end you have a `luna` executable and `luna --version` prints its version. The first release is **Alba** (0.1.0). luna itself runs on Linux (amd64, arm64 and riscv64); it builds programs for more systems, as [Targets](#targets) says.

You can download a release, or build luna from source.

## Download a release

1. Download the tarball of your architecture, and the file with the checksums. Use `linux-arm64` or `linux-rv64` in place of `linux-amd64` for those machines.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/luna-0.1.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.1.0/SHA256SUMS
   ```

2. Check the tarball against the checksums. The command prints `OK` for it.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Unpack it and put the directory on your `PATH`.

   ```sh
   tar -xzf luna-0.1.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.1.0-linux-amd64:$PATH"
   ```

4. Check the version.

   ```sh
   luna --version
   ```

   ```text
   luna 0.1.0 Alba (c29636b)
   ```

The directory holds `luna` and its `lib/`. Luna finds its files in a `lib/luna/` directory, next to the executable and in the three directories above it, so keep `lib/` next to `luna` and do not move the executable alone. A symbolic link to `luna` works, because luna finds the directory of the program it really runs:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.1.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna is a static program. It needs nothing else on your machine, and it does not use a compiler from your system.

## Build from source

You need one program: **xmake**, the build tool. Install it from [xmake.io](https://xmake.io).

1. Clone the repository and enter it.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Build luna.

   ```sh
   xmake
   ```

   The first build takes a long time. It downloads the seed, which is the release Alba, and checks it against the checksum pinned in `scripts/seed.lock`. The seed then builds luna's backend, which is LLVM, Clang and LLD, from Alpine's packages and LLVM's sources, and builds luna with it. Later builds reuse that work.

3. Check the version.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.1.0 creciente (3f9c2a1)
   ```

`xmake` writes the executable to `./luna`, in the repository root. The executable is about 257 MiB, because the compiler is inside it.

Docker is not needed. It is one more way to build luna, from nothing and with no earlier luna: `xmake f --gen0=docker`. It is how the project checks that the seed is honest.

## Targets

`luna build` makes static executables for these targets with the same `luna`, from any of them:

- Linux: `linux/amd64`, `linux/arm64` and `linux/rv64`.
- Windows: `windows/amd64`.
- macOS: `macos/arm64` and `macos/amd64`.

```sh
luna build -t linux/arm64 -t windows/amd64
```

The bundles with the C library, its headers and the runtime libraries of every target come with the release and with a build from source. You do not install anything for a target.

## Run the tests (optional)

`xmake smoke` runs every test. The tests run with an empty environment, so they show that luna needs nothing from your system. The run takes a while.

Next: [Your first program](hello.md).
