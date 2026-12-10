---
title: Install luna
order: 10
---

# Install luna

By the end you have a `luna` executable and `luna --version` prints its version. The current release is **Lucero** (0.2.0), the first beta. luna runs on Linux (amd64, arm64 and riscv64), macOS (Apple silicon and Intel) and Windows (amd64, Windows 10 version 1903 or later), and it builds programs for more systems, as [Targets](#targets) says.

There are three ways: the installer, a release archive that you download yourself, or a build from source.

## Use the installer

The installer downloads the release, checks it against the release's `SHA256SUMS`, unpacks it into one directory and changes nothing else on your machine. It never edits your shell's files: it prints the line for your `PATH` (on Windows it asks first).

On Linux and macOS:

```sh
curl -fsSL https://lunabox.org/install.sh | sh
```

On Windows, in PowerShell:

```powershell
irm https://lunabox.org/install.ps1 | iex
```

luna goes to `$HOME/.luna` (`%USERPROFILE%\.luna` on Windows). Inside that prefix, `versions/<version>/` holds `luna` and its `lib/`, and `bin/luna` is a link to it (on Windows, `current` is a junction to the version, and `current` is what goes on your `PATH`). Add the directory it tells you to your `PATH`, open a new terminal and check the version:

```sh
luna --version
```

```text
luna 0.2.0 Lucero (<commit>)
```

Both installers take the same two options. Each also reads an environment variable, which the option overrides.

| Option | Variable | Meaning |
|---|---|---|
| `--prefix DIR` (Windows: `-Prefix DIR`) | `LUNA_HOME` | Where luna goes. The default is `$HOME/.luna`. |
| `--version V` (Windows: `-Version V`) | `LUNA_VERSION` | The release to install, such as `0.2.0`. The default is the latest. |

Options reach the script after `sh -s --`:

```sh
curl -fsSL https://lunabox.org/install.sh | sh -s -- --prefix ~/tools/luna --version 0.2.0
```

On Windows, give the options to the script as a script block. `-AddToPath` adds luna to your user `PATH` without asking, and `-NoPath` never touches it:

```powershell
& ([scriptblock]::Create((irm https://lunabox.org/install.ps1))) -Prefix D:\luna -Version 0.2.0 -NoPath
```

The Unix installer needs `curl` or `wget`, `tar`, `gzip` and `sha256sum` or `shasum`, and it checks for them before it downloads anything. It picks the archive of your system and architecture. Run it again to update: it installs the new version, points `bin/luna` at it and removes the old one.

## Download an archive

Every release has one archive per system, and `SHA256SUMS` with their checksums. The archives of 0.2.0 are:

| System | Archive |
|---|---|
| Linux | `luna-0.2.0-linux-amd64.tar.gz`, `luna-0.2.0-linux-arm64.tar.gz`, `luna-0.2.0-linux-rv64.tar.gz` |
| macOS | `luna-0.2.0-macos-arm64.tar.gz`, `luna-0.2.0-macos-amd64.tar.gz` |
| Windows | `luna-0.2.0-windows-amd64.zip` |

They are on the [releases page](https://github.com/wux4an/luna/releases/tag/v0.2.0). Each holds one directory with `luna` (`luna.exe` on Windows), its `lib/` and the `LICENSE`.

1. Download the archive of your machine and the file with the checksums. Change the name of the archive below for yours.

   ```sh
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-linux-amd64.tar.gz
   curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS
   ```

2. Check the archive against the checksums. The command prints `OK` for it. On macOS, use `shasum -a 256` in place of `sha256sum`.

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   ```

3. Unpack it and put the directory on your `PATH`.

   ```sh
   tar -xzf luna-0.2.0-linux-amd64.tar.gz
   export PATH="$PWD/luna-0.2.0-linux-amd64:$PATH"
   ```

4. Check the version.

   ```sh
   luna --version
   ```

On Windows, in PowerShell, the same steps are these. Compare the hash that `Get-FileHash` prints with the line of the archive in `SHA256SUMS`:

```powershell
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-windows-amd64.zip -OutFile luna-0.2.0-windows-amd64.zip
Invoke-WebRequest https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS -OutFile SHA256SUMS
Get-FileHash luna-0.2.0-windows-amd64.zip -Algorithm SHA256
Expand-Archive luna-0.2.0-windows-amd64.zip -DestinationPath .
$env:Path = "$PWD\luna-0.2.0-windows-amd64;$env:Path"
luna --version
```

Luna finds its files in a `lib/luna/` directory, next to the executable and in the three directories above it, so keep `lib/` next to `luna` and do not move the executable alone. On Linux and macOS a symbolic link to `luna` works, because luna finds the directory of the program it really runs:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/luna-0.2.0-linux-amd64/luna" ~/.local/bin/luna
```

Luna is a static program. It needs nothing else on your machine, and it does not use a compiler from your system.

## Build from source

You need one program: **xmake**, the build tool. Install it from [xmake.io](https://xmake.io). `xmake` builds luna on Linux; for macOS and Windows, use a release.

1. Clone the repository and enter it.

   ```sh
   git clone https://github.com/wux4an/luna
   cd luna
   ```

2. Build luna.

   ```sh
   xmake
   ```

   The first build takes a long time. It downloads the seed, which is the release Alba (0.1.0), and checks it against the checksum pinned in `scripts/seed.lock`. The seed then builds luna's backend, which is LLVM, Clang and LLD, from Alpine's packages and LLVM's sources, and builds luna with it. Later builds reuse that work.

3. Check the version.

   ```sh
   ./luna --version
   ```

   ```text
   luna 0.2.0 creciente (<commit>)
   ```

`xmake` writes the executable to `./luna`, in the repository root. The executable is about 257 MiB, because the compiler is inside it. A build from a commit that is not a release says `creciente` (waxing) in place of the release's name.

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
