# Spec: builds on GitHub, a seed, and releases

Status: **phases 1 to 5 implemented** (2026-12-07; phase 4: Alba, 0.1.0; phase 5: no docker, the seed). read.txt point 6 (6.1–6.4). Release names: the user chose "words of the sky"
(Palabras del cielo): the seed is **Alba**, the first beta **Lucero**, then **Cénit**, and 1.0 **Eclipse**
(choice recorded from the names page).

## Objective

- luna is built and tested on GitHub, for every target.
- Docker leaves the build: what gen 0 takes from an Alpine container today comes straight from Alpine's
  packages (`.apk`, plain tar.gz), compiled by luna itself.
- luna cross-compiles luna, Zig's way adapted to luna.
- **Release Alba, the seed (0.1.0).** Made once every target passes, built by xmake and cross-compiled
  by luna. Every later build starts from it instead of docker.
- **Release Lucero, the first beta (0.2.0).** Made after Alba, automatically, by the pipeline from the
  seed.

## Where things stand

- **Target bundles:** `scripts/target.sh` already downloads Alpine's packages for a target and extracts
  them, with no docker: musl, kernel headers, libc++ and compiler-rt.
- **gen 0:** only gen 0 uses docker (`scripts/gen0/Dockerfile`, `build.sh`). An Alpine container gives:
  - g++ to compile LLD from source;
  - the static LLVM/Clang libraries (`llvm22-static`, `clang22-static`);
  - the `libluna_backend.a` host bundle;
  - the compiler-only `build/gen0/luna`.

## The phases

1. **CI as luna is today.**
   - A GitHub Actions workflow (`.github/workflows/ci.yml`) runs on pushes to `moon` and by hand. It
     does:
     - `xmake`, with gen 0 in docker, which the runners have;
     - the arm64 and rv64 bundles;
     - the quick suites;
     - `cross` under qemu-user, which the runner registers with binfmt;
     - the bootstrap, gen 2 == gen 3.
   - It uploads luna's tree (`luna` and `lib/`) as an artifact.
   - It caches `.downloads/` and gen 0, keyed by `scripts/alpine.lock` and `scripts/deps.lock`.
2. **The backend from packages, compiled by luna** (6.1).
   - `scripts/lib/backend.lua` downloads that target's LLVM and Clang `-static`/`-dev` packages and
     libstdc++ (pinned in `scripts/alpine.lock`, checked by sha256).
   - It compiles LLD and luna's backend glue (`src/backend/*.cpp`, the unchanged LLVM tool sources)
     with `luna c++ --target <triple>`. The file lists come from LLD's CMake, kept as data the way
     `scripts/xmake/luals.lua` keeps LuaLS's.
   - It joins everything into `lib/luna/host/<triple>/libluna_backend.a`, as gen 0 does now.
   - The compiler is a luna given on the command line: the seed once it exists, or any earlier luna.
   - The same module serves every architecture, so it is also how luna gets a backend for arm64 and
     rv64.
3. **luna cross-compiles luna** (Zig's way, 6.2). `luna build -t linux/arm64` (and `rv64`) on luna's own
   tree:
   - builds the target's backend with phase 2;
   - compiles the frontend for that target;
   - links a static luna for that architecture;
   - lays out its `lib/`.

   The target bundles keep coming from Alpine's packages, already arch-neutral downloads. Building
   musl, libc++ and compiler-rt from source for any triple, as Zig does, is the next step after the
   beta, together with macOS and Windows.
3b. **Windows and macOS targets, tested on their own runners** (the user, 2026-12-06: "use the actions of
   different OSes to test, and the multitarget win, mac, linux").
   - luna (on Linux) builds `-t windows/amd64` (mingw-w64 from its packages, LLD's COFF driver),
     `-t macos/arm64` and `-t macos/amd64` (Zig's approach: Apple's open-source headers and libSystem `.tbd`
     stubs shipped with luna, LLD's Mach-O driver).
   - CI's test matrix: the binaries luna builds for each target (@std's test files as binaries, as
     `tests/std/binaries.sh` builds them) run natively on `ubuntu-latest` (amd64), `ubuntu-24.04-arm` (arm64),
     `macos-latest` (arm64), `macos-13` (amd64) and `windows-latest` (amd64); rv64 stays under qemu.
   - What a target cannot do yet (a module that needs epoll or fork on Windows) is skipped by name with
     the reason, never silently.
   - luna itself running on macOS and Windows (the host port) is phase 5b, part of the beta.
4. **Alba, the seed (0.1.0).**
   - When phase 1 is green for every target (3b's matrix included), and phases 2 and 3 give working arm64 and rv64 lunas whose
     tests pass under qemu, the pipeline tags `v0.1.0` and publishes the release **Alba**.
   - It holds `luna-0.1.0-linux-{amd64,arm64,rv64}.tar.gz` (luna and its `lib/`), their sha256 sums, and
     notes.
   - `scripts/seed.lock` pins Alba's URLs and hashes.
5. **No docker.**
   - gen 0 becomes "download the seed, check its hash, run phase 2 with it". xmake and the luna path
     both do this.
   - Docker is not removed: it stops being the default and becomes the check (decision, 2026-12-06, the
     user left it to Claude). The seed path is how xmake, the luna path, CI and releases build luna; docker's
     gen 0 stays as the one way to build luna from nothing, with no earlier luna. A CI job runs it on a
     schedule (weekly) and by hand, and checks that the luna it gives builds the same luna as the
     seed-built one (gen 2 of both byte for byte). Without it, every luna would descend from Alba alone and
     nothing would prove that Alba itself is what its sources say (the "trusting trust" problem); with it,
     the from-nothing path keeps the seed honest at the cost of a weekly job.
   - The bootstrap's fixed point still holds: the generation built by the seed rebuilds itself byte for
     byte.
   - CI runs without docker.
5b. **The host port: luna runs on macOS and Windows** (the user, 2026-12-06: "the host port too, in the
   beta").
   - **The backend for those hosts.** LLVM, Clang and LLD built as static libraries for
     `aarch64/x86_64-apple-darwin` and `x86_64-windows-gnu`, by luna from LLVM's pinned sources, cross,
     in CI. The pins are in `scripts/deps.lock`, and the result is cached and stored as a release asset
     so it is built once per LLVM version. Phase 2's module grows a "from sources" mode for targets
     Alpine has no packages for.
   - **The frontend.** luna's C and @std's native cores behind small platform layers:
     - the event loop: epoll on Linux, kqueue on macOS, IOCP or WSAPoll on Windows;
     - processes: fork/exec or posix_spawn, and CreateProcess on Windows;
     - files and paths, terminals (termios, and the Windows console API), signals (and the console's
       Ctrl-C events);
     - `luna run`'s finding of its prefix.

     Each module of @std states per OS what works. Anything missing is a documented `unsupported`
     error, never a crash.
   - **luna cross-builds these lunas** with phase 3 (`luna build -t macos/arm64` on luna's tree). The
     CI matrix of 3b runs the quick suites with those lunas on their runners. The tests that need
     Linux-only things are skipped by name.
   - **Distribution:** Lucero ships `luna-0.2.0-{linux,macos,windows}-<arch>` archives (`.zip` for
     Windows).
6. **Lucero, the first beta (0.2.0).**
   - Luna.toml's version moves to 0.2.0.
   - The pipeline, now seeded by Alba and without docker, builds every target and every host (5b), runs the tests, tags
     `v0.2.0` and publishes **Lucero** the same way.
   - **The one condition of the user (2026-12-08): Lucero ships with LuaLS on macOS and Windows.** LuaLS has
     upstream releases for both, so it is portable; luna compiles it from the pinned sources for
     `aarch64/x86_64-apple-darwin` and `x86_64-windows-gnu` (luamake's per-OS source lists, as for Linux) and installs
     it beside those lunas, so `luna lint`, `fmt`, `lsp` and `doc` work there, tested on the macOS and Windows runners.
     Other gaps of the host port (the `build.lua` sandbox, parts of @std as `E0413`) may ship documented in the
     release notes.
   - Later releases follow this path. Their names are, in order, Cénit, …, and Eclipse at 1.0. The
     version's release name is shown by `luna version` (a `name` field in Luna.toml's
     `[package.metadata]`, or a table in `scripts/releases.lua`).

## Testing strategy

- **Each phase:** it ends green in CI before the next one starts.
- **The seed:** its tarballs are checked by downloading them in a clean job and running the quick suites
  with them.
- **Phase 2:** checked by `luna task parity` against docker's gen 0, while both exist. The backend it
  builds must work the same: the compiler and tools suites, then the bootstrap.

## Boundaries

- Always:
  - every download is pinned by sha256;
  - a release is made only when every target's tests pass in CI.
- Ask first: macOS or Windows runners; making the repository or the releases public.
- Never: a host compiler in the build (the runner's gcc or clang); a release made from a red pipeline.

## Decisions of phases 2 and 3 (2026-12-06)

1. **Pins in a file of their own.** `scripts/backend.lock` holds the LLVM monorepo's tarball (`llvm-src`, sha256) and,
   per architecture, the `.apk` files of `llvm22-dev`, `llvm22-static`, `clang22-dev`, `clang22-static`,
   `clang22-headers`, `libstdc++-dev`, `zlib-dev`/`-static` and `zstd-dev`/`-static` (version and sha256). The
   branch and the LLVM tag stay in `scripts/alpine.lock`, so a change of either only touches gen 0's stamp when
   gen 0 is what changed. `tests/build/unit/backend_test.lua` checks that the lock is complete and agrees with
   gen 0's versions.
2. **A task, not a build step.** `scripts/lib/backend.lua` is run by `luna task backend -- <arch>`, a plain
   Lua module that drives a luna given by `--luna` (or `$LUNA`, or the one running the task) as a child:
   `build.lua`'s sandbox takes only flags that cannot read a file, and a backend needs `-isystem` paths into
   unpacked packages, a program it built itself (llvm-tblgen) and 100 MB inputs. The task writes
   `lib/luna/host/<triple>/` (the archive, libstdc++, libz, libzstd) and `lib/clang/22/include`, and
   `build/backend/<triple>.stamp` (the archive's sha256), which `build.lua` takes in place of gen 0's stamp.
3. **What is compiled.** LLD (`lldCommon`, `lldELF`: the lists of `lld/*/CMakeLists.txt` in
   `scripts/lib/backend_units.lua`), luna's glue (`src/backend/*.cpp`) and the unchanged cc1/cc1as and LLVM tools
   (the same set gen 0 compiles), with `luna c++ -target <triple> -std=c++17 -O2 -DNDEBUG`, against **libstdc++**'s
   headers (`-nostdinc++ -isystem`, from `libstdc++-dev`: Alpine's LLVM is built with it, a libc++ object would not
   link). Version and revision files that CMake writes (`lld/Common/Version.inc`, `VCSVersion.inc`) are written by
   the task.
4. **llvm-tblgen without LLVM's build.** The options of the tools (`.td`) need `-gen-opt-parser-defs`. The task
   compiles four of LLVM's own sources (`llvm-min-tblgen.cpp`, `Basic/TableGen.cpp`, `OptionParserEmitter.cpp`,
   `Common/OptEmitter.cpp`) for the machine that runs it and links them with the host's `libLLVMTableGen.a` and
   `libLLVMSupport.a`: its output is byte for byte what gen 0's llvm-tblgen writes. No program of the host is used.
5. **The sources are extracted by luna.** The monorepo's tarball (258 MB) is read with `@std.archive` and a
   `filter` keeps only the directories listed in `backend_units.source_prefixes` (28 MB, 4 400 files); a sparse
   `git clone` is gone with docker.
6. **Objects are keyed by content.** Each object keeps the sha256 of its source (and of luna's own headers)
   beside it, and the whole directory is cleared when the flags or the pins change: a CI cache restored over a
   fresh checkout keeps its objects, which a comparison of times would not.
7. **The join is gen 0's.** `luna ld.lld -r` of every object and, in `--start-group`, the sorted
   `libclang*.a` (but `libclang.a`) and `libLLVM*.a` of the target's packages, then `luna ar rcs`. Which members
   `ld -r` pulls depends on the archives' order, so it is fixed.
8. **The downloads are fast.** Over HTTP/2 @std.http's client leaves the connection's flow-control window at
   65 535 bytes, which held a download to 64 KiB per round trip (390 KB/s: an hour for the packages), and widening
   it with `nghttp2_session_set_local_window_size` made `tests/std/http_h2_test.lua` time out (the server's
   accounting assumes the default). The task streams its downloads over HTTP/1.1 (`http2 = false`) with the
   body limit lifted, hash by hash. The window is for the HTTP/2 client's own work to fix.
9. **Cross-compiling luna is `luna build -t`.** `build.lua` builds luna's frontend for any target whose
   backend exists (`lib/luna/host/<triple>/libluna_backend.a` and its stamp); without it only LuaLS is built, with
   a warning, as before. A cross build also installs the target's backend beside its luna and LuaLS's tree with
   the target's binary (the flat `lua-language-server` stays where `luna task luals` and the cross tests look for it).
   `luna task dist -- <arch> [--out dir]` runs the backend, the cross build and copies what no architecture
   changes (`lib/luna/targets`, `lib/luna/docs`, `lib/clang`) from the tree that runs it: `dist/<arch>` is an
   install of luna for that architecture.
10. **CI.** `backend` (x86_64): the backend from packages replaces docker's, a luna is linked with it, and that
    luna runs the compiler, tools, run and build suites and the bootstrap (gen 2 == gen 3); the defined symbols of
    both archives are compared. `dist` (arm64, rv64): `luna task dist`, packed as `luna-linux-<arch>.tar.zst`.
    `quick-arm64` runs the quick suites with the arm64 luna on `ubuntu-24.04-arm`, `std-arm64` the @std binaries
    (no longer `experimental`), `quick-rv64` a reduced selection with the rv64 luna under qemu-user.
11. **xmake.** The xmake path still makes gen 0 in docker: phase 5 replaces docker in both paths with this module,
    and `luna task parity` keeps comparing them until then.

## Results of phases 2 and 3 (CI run 47715150417, 2026-12-06)

- `backend` (x86_64 from packages, 21 min on 2 cores): 562 835 940 bytes against docker's 535 462 026; the sets
  of defined symbols differ by templates and inline members (683 only in docker's, 1 916 only in the packages',
  of 147 078): compiler, tools, run and build suites pass with a luna linked to it, and the bootstrap gives
  gen 2 == gen 3. The same archive is made on the developer's machine and on the runner (same size).
- `dist`: luna for arm64 (8 min) and rv64 (11 min) from the amd64 luna. `quick-arm64` (all six groups, native),
  `std-arm64` and `quick-rv64` pass. The rv64 selection under qemu is `run test tools` (5 min) and `fmt project`
  (20 min); `compiler`, `build`, `doc` and `std` would take hours emulated.
- Per-architecture gaps, skipped by name: the safe-stack runtime does not exist for riscv64, and a binary of
  another architecture than x86_64 keeps brotli's error names (`tests/build/build.sh`, "parts"): the parts of
  a core are not separated there yet.
- Blocking phase 3b (Windows, macOS): none from phases 2 and 3. `backend.lua` is Linux and Alpine-only (packages
  per `arch`, musl triples, `ld -r` of ELF): macOS and Windows need the "from sources" mode of phase 5b; tests that
  assume Linux (`tests/run.lua`'s targets, helpers compiled with the host luna) now follow `env.arch`, not the OS.

## Decisions of phase 3b (2026-12-07)

1. **Zig's files, pinned.** `scripts/sysroot.lock` pins Zig 0.15.1's source tarball (sha256). From it luna takes `lib/libc/mingw` (mingw-w64's
   headers, CRT and libmingwex sources, winpthreads, `.def` files), `lib/libc/include/any-windows-any` and `any-macos-any` (the macOS
   headers), `lib/libc/darwin/libSystem.tbd` and `src/libs/mingw.zig` (whose source lists luna reads instead of copying). Nothing is
   committed. Licenses: mingw-w64's files are public domain, ZPL-2.1 or BSD-style per file, winpthreads MIT (COPYING.MinGW-w64 is
   copied into the bundle); the macOS headers are Apple's open-source releases under APSL 2.0, BSD or MIT, per file; libSystem.tbd lists
   symbol names only; compiler-rt is Apache-2.0 with LLVM exceptions. Each bundle has a `NOTICE`.
2. **Bundles by `luna task bundle -- <triple>`** (`scripts/lib/sysroot.lua`, run by the luna that has the new backend; no docker):
   `x86_64-windows-gnu`, `aarch64-apple-darwin`, `x86_64-apple-darwin`. Windows: `include/`, `lib/` with `crt2.o`, `dllcrt2.o`,
   `libmingw32.a` (generic + x86 + winpthreads sources), empty `libmoldname.a`/`libmingwex.a`, import libraries made by
   `luna cc -E -P` (for `.def.in`) and `luna dlltool`, and `libmsvcrt.a`, the UCRT's `api-ms-win-crt-*` merged, so clang's MinGW driver links
   the UCRT. macOS: `usr/include`, `usr/lib/libSystem.tbd`; the builtins go in the bundle's `lib/` and `luna.cfg` hands them to the
   linker (the resource directory is shared by both architectures). compiler-rt's builtins are compiled from the pinned LLVM sources
   (the extracted prefixes gain `compiler-rt/lib/builtins/` and `libunwind/include/`).
3. **Backend.** `luna ld.lld` gains `ld64.lld` and `lld-link`; the driver prepends the right name from the triple; MinGW is `ld.lld -m
   i386pep`. lldCOFF, lldMinGW and lldMachO are built in gen 0 (build.sh) and by `backend.lua` (`backend_units`, with their `Options.td`).
   Alpine's LLVM is built with libxml2, which lldCOFF's manifest merger pulls: `src/backend/xml_stub.cpp` stands in for its 16 functions
   (manifests are never merged). `luna dlltool` is llvm-ar's dlltool mode.
4. **Mostly static on macOS.** libSystem is dynamic (as Zig's); Windows is static over the UCRT's `api-ms-win-crt-*` DLLs (present on Windows 10+).
   No C++ library is made for these targets: programs are C (the runtime and @std need nothing else).
5. **The runtime of these targets** is an archive of its objects (`ar`): COFF's and Mach-O's linkers cannot `-r`. Windows: `-w`, no
   `LUA_USE_POSIX`, binary mode set at start, `.exe` appended to outputs, import libraries `ws2_32 bcrypt iphlpapi mswsock crypt32 userenv` on the link line.
   macOS: `-dead_strip`, and `-U _luna_mirror_valid` (a weak reference to luna's own frontend).
6. **What a system cannot do is refused at build time** (E0413, `src/cmd/build/platforms.lua`), not at run time.
7. **Tests.** `tests/std/binaries.sh` builds and runs the @std test binaries for the three targets natively on `macos-latest`, `macos-13` and
   `windows-latest` (Git Bash; no luna there: tests that start luna are skipped through E0413 or `skips.txt`). A module a system lacks is a named
   skip with the reason (`skip  <test> (<target>): <message>`); a test that fails there is named in `tests/std/skips.txt`. Wine 10 (64-bit) runs
   the Windows binaries on a Linux machine for a first look.

### @std per system (native cores; a Lua module follows the cores it requires)

| module (native core) | linux | macOS | Windows |
|---|---|---|---|
| bit, bytes, int64, encoding, hash, utf8, json, toml, yaml, markdown, mime, pattern, peg, regex, template, compress, embed, random | yes | yes | yes |
| env, fs, time, datetime, crypto (not tls), xml, html | yes | yes | yes (no POSIX modes or links; `fs.watch` polls) |
| process, signal, tty | yes | yes | no: `E0413` (CreateProcess, console events, console API: host port) |
| async, net (and tls, http, sql over them, cli's waits) | yes | no: `E0413` (kqueue is the host port) | no: `E0413` (IOCP) |
| sandbox (`@std.build`) | yes | no | no |
| sqlite | yes | yes | yes (its async waits are `E0413` where async is) |

Blockers for Alba (phase 4): none. For the host port (5b): the event loops (kqueue, IOCP), `process` on Windows, `signal`/`tty` on Windows, C++
bundles (libc++ for these targets), the sandbox, and UTF-8 paths on Windows (the narrow C API is used).


## Decisions of phase 4: Alba (2026-12-07)

1. **A tag starts it.** `.github/workflows/release.yml` runs on a push of a tag `v*`. A tag that is not exactly
   `v<Luna.toml's version>` (`v0.1.0-dryrun`) is a dry run: everything but the publication. `workflow_dispatch`
   (with a `tag`) is also there, but GitHub only runs a manual workflow that is on the default branch (`moon`), so a
   dry run is a tag push until this file gets there.
2. **A release is from a green commit.** `plan` finds the green `ci.yml` run of the tagged commit and fails without
   one (a dry run may use the latest green run). Its `workspace` artifact gives the tests' files; nothing else
   of CI is reused, because the release must say what it is.
3. **Built from the tag.** The build reads tags as plain files (build-info.md): the tag must be **lightweight**.
   `luna version` must print `luna <base> <Name> (<sha7>)` with an empty channel, in the amd64 build and in the
   arm64 and rv64 lunas (run under qemu in `dist`), or the job fails. A tag push cannot read the caches of a branch,
   so the amd64 luna is rebuilt from the green run's tree (xmake) and the backends of arm64 and rv64 are
   compiled again.
4. **Assets.** `luna-<version>-linux-{amd64,arm64,rv64}.tar.gz` (one directory with `luna`, `lib/` and `LICENSE`;
   sorted names, no owners, the commit's time: the bytes depend on the tree and the commit) and `SHA256SUMS`.
   `scripts/ci/release_pack.sh` makes them, `scripts/ci/release_verify.sh` checks them.
5. **Verification is the user's path.** In clean runners (ubuntu-latest, ubuntu-24.04-arm, and ubuntu-24.04 with
   qemu for rv64) the tarball is downloaded as an artifact, checked against `SHA256SUMS`, unpacked, run from another
   directory (`luna version`, a program run, and built except on rv64), then copied over a checkout and the quick
   suites run (rv64: `run test tools`, `fmt project`). Only `publish` (`gh release create`, title
   `luna 0.1.0 · Alba`, body `docs/releases/<version>.md` plus the checksums) needs all of them.
6. **Names.** `scripts/releases.txt` (`<version> <name>`): 0.1.0 Alba, 0.2.0 Lucero, 0.3.0 Cénit (provisional),
   1.0.0 Eclipse. It becomes `LUNA_RELEASE_NAME` in the build header. A release prints
   `luna 0.1.0 Alba (3f9c2a1)`; a build of a commit prints `luna 0.1.0 creciente (3f9c2a1)` (no name: it is not the
   release), and `--verbose` has `name: Alba` in both (the one it works towards).
7. **Flaky tests met.** Two timing tests failed once each and passed on rerun: `luna test --timeout` under qemu
   (a 1 s limit on an emulated machine) and `time.sleep` on Windows. They should get margins.

### What phase 5 needs

- `scripts/seed.lock`: the seed's URLs and sha256 (written after the release).
- A task (`luna task seed`) that downloads the seed for the host architecture, checks the hash and unpacks it;
  gen 0 becomes "seed + phase 2's `luna task backend`" in `xmake.lua` and in `build.lua`; `ci.yml` stops using docker
  (`build` job, the gen 0 image) and keeps a weekly job that builds gen 0 in docker and compares gen 2 of both
  paths byte for byte.
- A decision on the seed's version: Alba's luna says 0.1.0 and its backend is docker's; a luna built by it
  has a backend made from packages.

Result: release `v0.1.0` (commit c29636b, CI run of that commit green, release run 47939958558: dry run 47931152161)
published as "luna 0.1.0 · Alba"; `scripts/seed.lock` pins its assets. The first attempt of `verify rv64 run test tools`
failed on the `--timeout` flake and passed on rerun.

## Decisions of phase 5: no docker (2026-12-07)

1. **The seed task.** `luna task seed` (`scripts/lib/seed.lua`) and xmake's `scripts/xmake/seed.lua` read `scripts/seed.lock`,
   download the tarball of the machine's architecture into `.downloads/seed/`, check its sha256 and unpack it into
   `build/seed/` (a stamp with the hash skips it). xmake uses its own downloader and `utils.archive`, never a host compiler
   and no luna.
2. **gen 0 = seed + backend.** `build/gen0/luna` is a copy of the seed's luna (with `clang` and `clang++` symlinks), so it
   finds this tree's `lib/luna/`; the seed's `lib/luna/targets` and `lib/clang` are copied there (the Linux, Windows and
   macOS bundles, so `xmake bundle` is not needed), and `build/gen0/luna task backend` makes `lib/luna/host/<triple>/`.
   Both paths do it: xmake in `target("gen0")` (`gen0.build()`), the luna path in `luna task gen0`.
3. **Docker is behind a switch.** `xmake f --gen0=docker` (or `LUNA_GEN0=docker`) and `luna task gen0 -- --docker` build gen 0
   from nothing as before. The stamp of xmake's gen 0 starts with its mode, so switching rebuilds.
4. **CI.** `build` has no image step and a cache keyed by the seed's, the backend's and the build's files; the `backend` job
   (compare with docker's, a luna linked with the packages' backend) is gone: the main luna is that luna. `release.yml` the same.
5. **The weekly check** (`gen0-docker.yml`, schedule, by hand, and a push to `pipeline` that changes it). `seed` builds luna
   from the seed and bootstraps it; `docker` builds luna from docker's gen 0, bootstraps it with its own backend (gen 2 == gen 3 in
   that path too), then bootstraps again linked with the seed path's backend and compares gen 2 of both. The backends are
   different files made by different compilers, so the comparison links the same one: what it proves is that the luna each
   compiler builds is the same bytes.
6. **The seed's version.** Alba's luna says 0.1.0 and its own backend is docker's; a luna built by it has the packages' backend.
   The next seed is chosen when a release is better than Alba as a starting point (`scripts/seed.lock` is replaced by hand).

### Results of phase 5 (2026-12-08)

- CI run 47952406075 (green, every job): `build` 3 min 21 s with the tree cache of the previous run; cold, with the seed
  and the backend made from nothing, 12 min 52 s (run 47949162918). No docker anywhere in `ci.yml` and `release.yml`.
- First weekly check, run 47952405996 (green): seed path 10 min 18 s, docker path 19 min 27 s. Gen 2 of docker's gen 0 linked
  with the seed path's backend == gen 2 of the seed path == gen 3 of both:
  `224563caf77d4b94274ab96ba08c8aa08b02fd54a39e653d055a1e832efb025b`. With its own backend docker's path is a fixed point too
  (`2dcb4179...`), a different luna only because the backend archive inside it is a different file.
- Found on the way: a Windows runner cannot unpack the symlinks of `build/backend/pkgs` (excluded now, as gen 0 is); xmake leaves
  no `build/gen0.stamp`, which the luna path's bootstrap wants (the docker job writes it); `archive.extract` needs `max`
  above its 1 GiB default for the seed (about 1.2 GB unpacked).
- Not run in CI: `luna task parity` (it needs both paths in one tree, as before phase 5); it was not changed.

## Decisions of phase 5b, stage 1: luna on macOS (2026-12-08, in progress)

1. **The backend from sources.** `scripts/lib/backend_src.lua` compiles LLVM's and Clang's libraries for
   `aarch64/x86_64-apple-darwin` with `luna c++ -target`, against libc++ of the macOS bundle. The file lists
   (`scripts/lib/backend_src_units.lua`: 109 libraries, 2 491 sources, 236 tablegen commands) are read from the pinned
   tree's CMake files by `scripts/gen_backend_units.lua`, keeping only the members Alpine's Linux backend pulls in
   (`ld.lld --why-extract`) and the X86, AArch64 and RISCV targets. llvm-tblgen and clang-tblgen are built for the
   build machine from the same sources and Alpine's static libraries; `config.h`, `llvm-config.h`, `Targets.def` and the
   rest are the tree's `.cmake` templates filled in by the module. Compression (zlib, zstd) is off in this backend:
   luna links @std.compress's copies only. The result is one `ar` archive (Mach-O's linker has no `-r`).
2. **libc++ for the bundles** (`scripts/lib/libcxx.lua`): libc++ and libc++abi compiled from the same sources into
   `usr/lib/libc++.a`, headers (with a generated `__config_site`) under `usr/include/c++/v1`, libunwind's headers in
   `usr/include` (the unwinder is libSystem's). A C++ program for macOS links with the default flags.
3. **Frontend layer** (`src/std/os.h`): `luna_notifier` (eventfd, a pipe elsewhere), `luna_os_executable`
   (`_NSGetExecutablePath`), `luna_os_cpus`, sockets without `SOCK_NONBLOCK`/`accept4`/`MSG_NOSIGNAL`. @std.async's poller is
   epoll on Linux and kqueue elsewhere; @std.net waits in 20 ms slices where `ppoll` is missing. The driver passes
   `--ld-path=<its own path>` itself (the cfg files say `/proc/self/exe`) and defaults to the host's darwin triple.
4. **Not yet:** LuaLS is not built for macOS (lint, fmt, lsp, doc), the sandbox of `build.lua` is not ported, `fs.watch`
   polls, and nothing of the above has run on a Mac yet: the first CI run of `dist-macos`/`quick-macos` decides.

### Results of the first stage of 5b (CI run 48033080484, 2026-12-08, commit a531562)

- Green: `dist-macos` (arm64 1 h 44 min, amd64 1 h 22 min, warm from the cache of the earlier failed runs: the objects are saved with
  `actions/cache/save` under `if: always()`, so a failure keeps its progress; a cold build compiles 2 491 LLVM/Clang files and 71 of libc++,
  about 2.5 hours at 4 cores), `std binaries macos/*` and `std macos/*` (kqueue's @std.async, net, tls, http, sql pass as macOS binaries),
  `quick-macos` on `macos-latest` and `macos-15-intel` (`luna version`, `luna run`, `luna build` for macOS and `-t linux/amd64`,
  `luna cc` and `luna c++`), `bootstrap` and the Linux suites.
- Not green yet, recorded: the `run test tools` suites on macOS (step marked `continue-on-error`: `tests/compiler/tools.sh` and friends assume ELF
  and Linux's compiler-rt runtimes), no bootstrap on the Mac runner, no LuaLS (lint, fmt, lsp, doc), no sandbox, `fs.watch` polls, and the
  named skips of `tests/std/skips.txt` (unnamed-datagram addresses, UDP truncation through `MSG_TRUNC`, `lo0`, bad IP text accepted by
  macOS's `inet_pton`, closed listener answering reset).
- What the Windows stage needs: the same layers (`os.h`, `winposix.h`): an IOCP or WSAPoll poller in `async/native.c`, `CreateProcess` in
  `process`, the console API for `tty`/`signal`, `build.executable`'s flags (the `windows` branch of `runtime.ldflags` is there), a
  libc++ for the MinGW bundle (`scripts/lib/libcxx.lua` is Mach-O-free), the backend from sources for `x86_64-windows-gnu` (`backend_src.lua`
  with LLD's COFF in the join), LuaLS and the sandbox for both systems, and the executable path (`GetModuleFileName`) in `os.h`.

## Decisions of phase 5b, stage 2: luna on Windows (2026-12-08, in progress)

1. **The backend and libc++ from sources, as for macOS.** `scripts/lib/backend_src.lua` compiles the same 109 libraries for
   `x86_64-unknown-windows-gnu` (`backend.ARCHS["x86_64-windows"]`), with the MinGW configuration of LLVM's headers (no
   `LLVM_ON_UNIX`, psapi, forward slashes, `.dll`); LLD's COFF and MinGW drivers were already in the join. The bundle gets
   `scripts/lib/libcxx.lua`'s libc++ and libc++abi plus **libunwind's sources** (`Unwind-seh.cpp` and friends: x86_64 MinGW's
   exceptions are SEH) in one `lib/libc++.a`; libc++ takes Windows' thread API and builds with
   `_LIBCPP_DISABLE_VISIBILITY_ANNOTATIONS` (a static library: no dllimport/dllexport). The bundle's `luna.cfg` says
   `-stdlib=libc++`. A C++ program with exceptions, threads and `std::filesystem` links with the default flags.
2. **`luna.exe`** is `luna task dist -- windows/amd64` (`dist-windows` in `ci.yml`, cached and saved like `dist-macos`; the macOS
   jobs now restore any earlier cache by prefix, since each object is already keyed by its source and flags). Lua's libraries
   are compiled without `LUA_USE_POSIX`, as the programs luna builds for Windows are. LuaLS is not built (no lint, fmt, lsp, doc).
3. **UTF-8 everywhere without wide APIs.** `src/runtime/runtime.c` carries a hand-written `.rsrc$01` section with an application
   manifest whose `activeCodePage` is UTF-8 (Windows 10 1903 and later): every narrow API, `argv`, `getenv` and the C library's
   file functions take and give UTF-8, in luna.exe and in every program luna builds for Windows (no resource compiler needed).
   The executable path and the processes' command lines and environments are converted to and from UTF-16 explicitly.
4. **Platform layer.** `src/std/os.h`: the notifier is a manual-reset event, the executable path is `GetModuleFileNameW`, the
   CPU count is the affinity mask. **@std.async**'s poller watches handles (the module calls them descriptors): waitable ones
   (processes, events, the console) in one `WaitForMultipleObjects`, pipes with `PeekNamedPipe` on a 2 ms tick while any is
   watched, files always ready; sockets are not in it. **@std.process** (`spawn_windows.c`): `CreateProcessW` with only the three
   standard handles inherited, a job object for `group`, `kill` ends the program (there are no signals), pipes of a megabyte read
   by polling, `run`'s input written by a thread, `files` refused. **@std.signal** (`signal_windows.c`): `INT` (Ctrl-C), `QUIT`
   (Ctrl-Break), `HUP` (console closed) and `TERM` (shutdown) from `SetConsoleCtrlHandler`; the others are unknown there.
   **@std.tty** (`tty_windows.c`): console modes, virtual terminal processing and input, key events handed on as UTF-8.
5. **Not ported, refused with `E0413`:** `@std.net` (and tls, http, sql over it: Winsock), `@std.sandbox`. In luna.exe those two
   modules raise when opened. Dependencies (`luna add`, `tidy`, the mirror and the guard's lock beyond a `LockFileEx`) report
   `unsupported` on Windows.
6. **LuaLS on Windows and macOS** (Lucero's one release condition). Compiled by luna from `deps/luals-<version>/` with
   `scripts/lib/luals_units.lua`'s lists, never downloaded. Windows: bee.lua's `_win.cpp` family, `Windows.h`-style includes
   answered by lower-case wrappers written into `build.out` (the build machine's file system is case sensitive),
   `stacktrace_win.cpp` with `INITGUID` (DbgEng's interfaces by GUID), `bee_utf8_crt.cpp`, and the import libraries by name
   (`ole32`, `ws2_32`, `dbghelp`, `api-ms-win-core-synch-l1-2-0` for `WaitOnAddress`...). macOS: no static executable, and bee.lua's
   file watcher needs the CoreServices framework, which the bundle does not have: `src/luals/macos/CoreServices/CoreServices.h`
   (the names `filewatch.h` uses) and `filewatch_stub.cpp` take the place of `filewatch_osx.cpp`, so LuaLS there reports no file
   events (it reads files when asked; editors do their own watching). The binary is installed beside luna by `luna task dist`
   (`lib/luna/tools/luals/bin/lua-language-server[.exe]`).
7. **The sandboxes.** `@std.sandbox` is portable C (its allocator, count hook and value copies); only the monotonic clock was
   POSIX (`QueryPerformanceCounter` on Windows), so it runs on all three systems. build.lua's sandbox is Lua: its path rules
   (`permissions.lua`: roots `C:/` and `//share`, `\` normalised to `/`, case-insensitive matching only on Windows), `run:<name>`
   (`name.exe` is `name`), PATH split on `;`, and the environment names (case-insensitive on Windows) are per system; the
   permission model itself is unchanged.
8. **The bridge.** The transport is per system: FIFOs on Linux and macOS (`mkfifo`), named pipes on Windows
   (`\\.\pipe\luna-bridge-<hash of the host directory>-<name>`, made by `src/std/fs/fifo_windows.c` and spelled the same way by the SDK,
   which stays core Lua). A host is alive by pid **and start time**: `/proc/<pid>/stat` field 22 on Linux, `sysctl KERN_PROC_PID`
   on macOS, `OpenProcess` + `GetProcessTimes` on Windows (`fs.native.process_start`). The runtime directory is
   `$XDG_RUNTIME_DIR` or luna's cache (`%LOCALAPPDATA%\luna\cache` on Windows). Known limits on Windows: an unconnected server
   pipe is polled on a short tick, pipes use the default DACL, and a plain-Lua SDK cannot learn its own pid.

### Results of the second stage of 5b (CI run 48180303824, 2026-12-08, commit 6636b66)

- Green, every job: `dist-windows` (backend objects cached; warm 6-7 min, cold about 2 h 40 min at 4 cores: 2 345 files of LLVM, Clang and
  LLD, then LuaLS), `std-windows` (the @std tests as Windows binaries with the Windows luna: process, signal, tty, async, sandbox, bridge's
  parts that do not start a host), `quick-windows` (`luna version`, `luna run`, `luna build` for Windows and `-t linux/amd64`, `luna cc`
  and `luna c++`, and in a `luna init` project `fmt --check`, `lint`, `doc`, `test`), `dist-macos` with LuaLS, `quick-macos`, Linux.
- Not green, recorded (the steps are `continue-on-error`): the `lint fmt lsp doc` and `run test tools` suites on Windows. What they
  say is the system's, not luna's: tests that make symbolic links, FIFOs and `/tmp` paths, `env -i` expectations in MSYS path
  spelling, and the LSP client of the tests building `file://C%3A/...` URIs by hand. `luna lsp` itself answers `initialize` through
  LuaLS (diagnostic step of `quick-windows`). Their Windows port is a task of the beta.
- `std macos/arm64` was cancelled by the runner (after 15 minutes, no log) in three runs and passed when re-run: an infrastructure
  flake that a `gh run rerun --failed` clears.
- Found on the way, each a line in AGENTS.md or the code: `InitLLVM` rewrites `argc`/`argv` on Windows; Clang's MinGW driver appends
  `.exe`; `fs.stat` gives no inode on Windows (`GetFileInformationByHandle` does); LuaLS writes CRLF to a pipe and lower-case drives in
  URIs; `clear_env` keeps `SYSTEMROOT`; `@std.path` knows `C:/`.
- What phase 6 needs: `release.yml` builds `luna-<version>-windows-amd64.zip` (luna.exe, `lib/`) and the macOS archives from the same
  `luna task dist -- windows/amd64|macos/arm64|macos/amd64`; the cache keys of `dist-*` are by prefix, and a tag cannot read a branch's
  cache, so a release job starts cold (windows about 2 h 40, macOS about 2 h 30 each: give it `timeout-minutes: 350`); the Windows archive has
  no symlinks (checked) but is 200 MB, so zip it with `-9`; `verify` jobs on `windows-latest` and `macos-*` can reuse `quick-windows`'s steps.

## Decisions of phase 5b, stage 3: LuaLS working on macOS and Windows (2026-12-09, in progress)

Lucero's one release condition: `luna lint`, `fmt`, `lsp` and `doc` really work on both systems, proved by their suites on the
runners (`quick-macos`, `quick-windows` in `ci.yml`), not by a by-hand step. What the suites found, and what was done:

1. **A site that a case-insensitive file system can hold.** `luna doc` wrote `User.html` (the class) and `user.html` (the module):
   one file on Windows and macOS. `site.file_of` now gives a name with capitals that another name differs from only by them the
   suffix `.case` (`User.case.html`, `User.case.md`); the set of such names is found at the start of each `site.build`, so a site
   keeps its names when nothing collides and is the same on every system.
2. **Paths across drives.** Nothing climbs from one drive to another. `paths.from_cwd` returns the absolute path for another drive
   (and `..` for an ancestor of the current directory, which it spelled with a detour before). LuaLS joins `docScriptPath` to the
   workspace's path as a string: a luna installed on another drive than the project copies `luna/doc.lua`, named by its content, to
   the temporary directory when that is the project's drive. The plugin's `--build-script` match ignores the slash and the case
   of the drive.
3. **File URIs with a drive.** `luna lsp` reads and writes `file:///c%3A/a/b` as `C:/a/b`, as editors spell them; the tests'
   client does too.
4. **What LuaLS watches.** bee.lua's file watcher on macOS was a stub (stage 1, decision 6), so LuaLS never noticed `luna lsp`
   rewriting its settings file (`workspace/didChangeConfiguration` does nothing when `--configpath` is given: LuaLS returns
   at once). The stub now looks at the watched directories once a second (`src/luals/macos/filewatch_stub.cpp`: a snapshot
   of paths, mtimes and sizes, `modify` for a changed file, `rename` for one that appeared or went, up to 50 000 entries a
   root) and reports what changed, which also gives macOS LuaLS the file events an editor without its own watcher needs.
5. **The tests are written for every system.** A test that makes a symbolic link, a FIFO or a POSIX mode is skipped on Windows,
   by name, with the reason in its name (`posix(name, reason, fn)` in the files that need it): `@std.fs` has no links, FIFO files
   or modes there. Process lists (`tests/lsp/lib/client.lua`) are `/proc` on Linux, `ps` on macOS and PowerShell on Windows.
   Shell suites use physical temp paths (`pwd -P`: macOS's `/var` is `/private/var`) and `grep -E` (BSD grep has no `\|`). LuaLS
   is several times slower on Windows (a lint of one file of `src/std` takes 30 s): the suites' per file timeout is tripled there.
   `tools.sh` skips on macOS what needs ELF files (`readelf`, `strip`'s and `objcopy`'s section checks) and the Linux compiler-rt
   runtimes (UBSan, coverage, profile, safe-stack), which the macOS bundle does not carry (builtins only).
6. **The checkout is luna's own tree.** `quick-macos` and `quick-windows` unpack luna into the checkout, as the Linux jobs do: the
   tests of `luna doc` in `src/std` and of the tour need `src/std` and `docs/` beside the binary.
7. **The bridge's pipes on Windows** (stage 2, decision 8, known limits): `fs.mkfifo` gives the pipe a security descriptor with one
   entry, the user running luna (protected DACL, remote clients refused); an unconnected server pipe pauses 5 ms and doubles
   the pause up to 40 ms until a client comes (a nonblocking named pipe has no connect event, and an overlapped one would put an
   OVERLAPPED on every read and write; an idle host went from 200 wakeups a second to about 25); and `fifo:gone()` tells the host
   that a client that was connected has broken its end: the SDK is plain Lua and cannot learn its pid on Windows, so it records
   pid `0`, and the host treats such a client as alive only while its request pipe is not broken (`host.client_gone`).
8. **`fs.realpath` on Windows** gives the file system's own spelling (`GetFinalPathNameByHandle`: long names, `/`), so `RUNNER~1` and
   `runneradmin` are one directory everywhere luna compares paths; `paths.from_cwd` does the same for the path it is given.
9. **`luna init`** walked up to `/` and failed at `C:` on Windows (a project outside a git tree); `luna bridge bundle` builds for the
   system luna runs on (it made Linux binaries on macOS); the bridge's pid file and hello line carry a start time that is text on
   macOS (`ps -o lstart=`'s), where host and SDK looked for digits: no host was ever alive there.
10. **Not done, stated**: `@std.net` over Winsock (so tls, http, sql, `luna doc --serve`, `luna --tour` and `luna add`/`tidy` stay
    `E0413` on Windows: the tests that serve or fetch are skipped there by name, `needs_net`), and three of the bridge's end to end
    tests on Windows (`--dev` reload, a client that dies without `bye` being dropped through `fifo:gone()`, malformed frames): that
    suite does not gate there. It gates on both macOS runners.

### Results of the third stage of 5b

- Gating on `quick-macos` (both runners) and `quick-windows`: the `lint`, `fmt`, `lsp` and `doc` suites, and `run`, `test`, `tools`
  (what a system cannot do is skipped by name with its reason). The bridge's end to end suite gates on macOS and runs, without gating,
  on Windows. The Windows luna passes 4 of the 4 LuaLS suites in about 9 minutes.
- `release.yml` (phase 6) needs: the `dist-windows` and `dist-macos` jobs of `ci.yml` (a release job starts cold, see stage 2), a
  `verify` job per system that runs `lint fmt lsp doc run test tools` from the release's own archive unpacked into a checkout (luna
  beside `src/` and `docs/`), and the Lua 5.1.5 download of `ci.yml` for the bridge's suite.

## Decisions of phase 5b, stage 4: the network and the bridge on Windows (2026-12-09)

Stage 3 left Windows without `@std.net` (so without tls, http, sql's server side, `luna doc --serve`, `luna --tour`), without
`luna add`/`tidy`, and with a bridge suite that did not gate. Stage 4 closes them: after it nothing of `@std` is `E0413` on
Windows (`platforms.lua` lists no module there) and the suites that gate on Linux gate on Windows too.

1. **Bridge liveness on Windows** (luna-bridge.md, decision 20). A client that dies is noticed by its request pipe
   (`fifo:gone()`, `req:gone()` in the box), not by a pid the plain-Lua SDK cannot know; the welcome is sent from a task of
   its own (a server pipe takes no write before its client connects); the `--dev` generation file is rewritten with retries
   (Windows refuses the replacement while a box reads it); a failing bridge test prints the host's log. What the first
   real runs added: a Windows named pipe serves one client at a time, so a test that keeps its end of the host's `connect`
   pipe open locks every other engine out (the test closes it, as a real client does); and a test that writes its own pid
   into the host's pid file must remove it before anything can fail, or `Project:close` kills the test process (exit 137).
2. **The SDK waits with the engine's own sleep** (luna-bridge.md, decision 21): `luna.config{ sleep = fn }`. Core Lua on
   Windows has no way to wait, so without one the SDK reads the clock (a core busy while it waits, stated in the guide); a
   process per tick (`ping`) would flash a console window in LÖVE. `@std.process` results gained `cpu` (user plus system
   seconds: `wait4`'s rusage, `GetProcessTimes`) so the bridge's "waiting is not a busy loop" check reads the engine's CPU
   time from outside on every system: `os.clock` is the wall time on Windows.
3. **Dependencies on Windows.** The mirror of locked dependencies (`.luna/deps/stamp`, an HMAC over the lock's hash and
   every entry's size and times) was POSIX-only and stubbed to "unavailable" on Windows, so `luna add`, `luna bridge add` and
   a project's modules failed there (`E0002`). `src/core/compiler.c` now has one portable layer (`mirror_lstat`,
   `mirror_list`) over `lstat`/`scandir` and `GetFileAttributesEx`/`FindFirstFile` (a reparse point is "anything else", like a
   link); times are 100 ns ticks of the last write and of the creation. The key file's owner and mode checks do not exist
   there (the profile's ACLs are the privacy), and files are written in binary mode: a text-mode stamp would never verify.
4. **`@std.net` over Winsock** (`src/std/net/native.c`). A `SOCKET` lives in the module's `int` as handles do elsewhere; each
   call has a `w_*` wrapper so the bodies read as the POSIX ones, and `wsa_errno` turns `WSAGetLastError` into the errno of
   the same meaning (`errno` is never read after a Winsock call: `src/std/crypto/tls.c` did, and a reset became "would
   block", so a handshake with a peer that was not TLS never ended and ACME's fetches failed with "permission denied" from a
   stale value; `socket_errno()` fixed both). Sockets join the poller as a kind (`src/std/async/native.c`): they are asked
   with `WSAPoll` on the same short tick as pipes (a failed connect reports `POLLHUP`/`POLLERR` since Windows 10 2004); a
   closed handle answers `POLLNVAL`, which wakes the waiter. Decisions: `reuse_address` is a no-op (on Windows
   `SO_REUSEADDR` lets another program take a bound port, and a listener there never waits for TIME_WAIT); `reuse_port` answers
   `EOPNOTSUPP`; a datagram larger than the buffer is `WSAEMSGSIZE`, which is read as the truncation Linux reports; DNS runs
   on pthread workers (`getaddrinfo` blocks; the core threads were already the design); a server with a task waiting in
   `accept` is closed at once (Linux's `shutdown` ends a listener, Windows' does nothing to one and it kept accepting
   connections until something woke the waiter: a fetch right after `shutdown` was accepted and then reset).
   AF_UNIX works for streams, with the file as a reparse point: `fs.stat` says `socket` for it (the tag `0x80000023`), a
   drive path is absolute, and a missing path is `not_found`. The abstract namespace is Linux's (`net.unix` answers
   `unsupported`) and Windows has no AF_UNIX datagrams (the error is Winsock's, never a crash).
5. **An HTTP client retry that the system's order of events hid.** A write that fails on a pooled connection the server
   closed (Windows has the reset already; Linux's write succeeds and the read fails) is retried like the read: `received`
   still says what the last response did, so the retry condition now also takes "the request was not sent".
6. **Skips are measured.** `tests/std/skips.txt` names what Windows cannot do, with the reason: modes and links
   (`"600"` is `"666"`, no `fs.symlink`), the signals it lacks (USR1/USR2; `kill("TERM")` ends a process with no handler),
   passing descriptors to a program (`from_fd`, `http` workers), AF_UNIX datagrams, `lo` (its loopback is "Loopback
   Pseudo-Interface 1"), `/proc/self/fd`, the host name for 127.0.0.1, a refused connect to a closed loopback port taking
   2 s (measured: one refused fetch 2 s, three 6 s, also with `SIO_TCP_INITIAL_RTO` set to no SYN retransmissions, which
   was removed), a send that takes a 64 MiB write at once (measured: it answers in 0.00 s with the write done), and the RST
   of a write to a closed connection reaching the next read ahead of the end of the stream. Everything else runs.
7. **A closed socket frees its number and wakes its waiter** (`async._forget`, package-private). A Windows handle's number
   is reused at once, and `async.ready` refuses a descriptor already awaited: closing a server with a task in `accept`
   (needed on Windows, see 4) left the old registration under the number of the next socket, and every HTTP test failed with
   "already awaited". `net` now closes a server or a datagram socket, calls `async._forget(fd)` (the waiters are woken with a
   `closed` answer on the next turn) and keeps shutdown-then-close for connections, because a TLS context is freed by the
   close and must not go under a task that is writing with it.
8. **`@std.fs` differences that the dependency cache exposed.** `fs.remove` clears the read-only bit first (POSIX removes
   read-only files; the cache's trees are read-only and `discard` could not delete them); `fs.touch` sets the times of a
   directory through a handle opened with backup semantics (`luna test` of a native module failed with "permission
   denied"); `fs.stat` says `socket` for an AF_UNIX file; a FIFO's pipe stays registered until `fs.remove` of its path (the
   host's check of a client opens and closes the pipe, which dropped it before the client's box had opened it: the
   `--dev` bridge test failed that way, one run in three); the dependency cache's owner and mode checks do not exist on
   Windows (a directory that is a real directory is private there), and the guard's `LockFileEx` lock is taken on a byte far past
   the lock file's text, because a Windows lock is mandatory and the process that asks who holds it could not read the
   owner's pid.
9. **Reproducible Windows programs.** `luna build` for Windows links with `--no-insert-timestamp`: the PE header carried the
   link time, so two builds of one project differed at byte 129. The deps suite's reproducibility test found it.
10. **The tests that name an OS difference.** The deps and lsp tests that need symbolic links, modes, devices, or file names
    with a quote or a newline are skipped on Windows by name with `posix(name, reason, fn)`; a binary test file whose only
    test cannot pass on a system is skipped by the file's header (`skip-on`, as `http_workers_test`: a file with all its
    tests skipped has no passing test and the driver fails it). A failure message says what it got: the process listing
    of the lsp tests (PowerShell's first query takes more than a minute on a busy runner: three minutes and a second
    try), a write to a server that is gone (its exit code), the ACME manager's log, the HTTP tests' codes. The middleware's
    explanation tests cache the linter's report first: the 10 s budget of the explanation after a failure is a design
    (an error is never held up by its explanation) and a cold LuaLS on a slow runner can miss it, so no deadline decides
    what those tests see.

### Results of the fourth stage of 5b

- Run 48370796462 of `ci` on `pipeline` (commit c1ba29f) is green on Linux (amd64, arm64, rv64), macOS (arm64, amd64) and
  Windows (one macOS job was cancelled by the runner and rerun). What runs on Windows now: `@std.net` (TCP, UDP, DNS, AF_UNIX streams),
  `tls`, `http` (server, client, h2, WebSocket, SSE, middleware, acme, jar), `sql`/`sqlite`, `luna add`/`tidy`/`bridge add`
  and the dependency mirror, `luna doc --serve`, `luna --tour`, and the bridge (liveness by pipe, `--dev`, packages).
  `platforms.lua` lists nothing as unsupported there.
- Gating on Windows: `std-windows` (every `tests/std` file as a binary), and in `quick-windows` the bridge suite, the lint,
  fmt, lsp and doc suites, `run`, `test`, `tools`, and the deps suite (unit and end to end, `luna add`, `tidy`, native
  modules, a reproducible build of one lock from two directories).
- Remaining Windows skips (`tests/std/skips.txt`, each measured or named by an OS difference): POSIX modes and links; USR1 and
  USR2 and a TERM that a process can catch; passing descriptors to a program (so `from_fd` and the HTTP workers); AF_UNIX
  datagrams and the abstract namespace; the loopback is not `lo`; `/proc/self/fd`; reverse DNS of 127.0.0.1 names the
  machine; a refused connect to a closed loopback port takes 2 s (also with `SIO_TCP_INITIAL_RTO`); `send` takes a 64 MiB write
  at once; the reset of a write to a closed connection reaches the next read ahead of the end of the stream. Not a skip but
  unfinished: terminals (ConPTY) are not wired in, so the tests that need a pty are skipped as before.
- The lsp flake (`child:write: stdin: broken pipe` at the start of a test, once in about six Windows runs) was not
  reproduced with its cause visible: `luna lsp` prints nothing when it dies, and the test client now reports how the server
  ended (code, signal, seconds) when a write to it fails, so the next one names it. `luna lsp` also writes which task ended
  the server first when it ends on its own.
- `release.yml` (phase 6) needs, beyond stage 3's list: the Windows `verify` job runs the deps suite and the bridge suite
  (both gate in `quick-windows` now) and `std-windows`' binaries; nothing of the network needs a runner with an
  open internet (every test serves on loopback); the verify jobs for Windows should allow three minutes for the first
  PowerShell process listing; and `tests/std/skips.txt` is part of what the release job needs from the checkout.

## Decisions of phase 5b, stage 5: @std is correct on Windows and macOS (2026-12-09)

Stage 4 left no module refused, but `tests/std/skips.txt` hid many real bugs behind "differs on Windows". After this stage a line of
that file is either a concept the system does not have or a measured difference of the system, each with its reason, and every
other difference is fixed in luna. What was found:

1. **Files on Windows take UTF-8 names through the wide API** (`src/std/winfs.h`, included last by `fs/native.c`, `fs/fifo_windows.c`
   and `env/native.c`). `open`, `stat`, `mkdir`, `rmdir`, `unlink`, `rename`, `chmod`, `link`, `opendir`/`readdir`, `realpath`,
   `getcwd`, `chdir` and `mkostemp` are replaced there by functions that convert a UTF-8 name to UTF-16 (so `/tmp/ñandú` works whatever
   the code page and the manifest say), turn `/` into `\`, and put a name of 240 characters or more in its `\\?\` form (no MAX_PATH).
   Their answers are POSIX's: `ENOTDIR` when an ancestor of a missing path is a file (`PATH_NOT_FOUND` is also what Windows says for
   that), `EISDIR` when a directory is opened as a file, `EBUSY` for a sharing violation, `ENOTEMPTY`, `EEXIST`...; `fs.stat` has 64-bit
   sizes, nanosecond times from the 100 ns ticks (`1000000000.5` is no longer `1000000000`) and the volume and file index for
   `inode`/`device`; `/dev/null` is `NUL`. Files are opened with `FILE_SHARE_DELETE`, so one can be removed or renamed while open, as
   on POSIX (the "permission denied" of `fs.remove` after a test left a file open); `rename` replaces a read-only destination (POSIX looks
   only at the directory); `fs.touch` sets the times of a read-only file or a directory through a handle that asks only for
   `FILE_WRITE_ATTRIBUTES`. `env.cwd` and `fs.cwd` give the directory as it is on disk (`runneradmin`, not `RUNNER~1`).
2. **`fs.watch` on Windows is `ReadDirectoryChangesW`** (`notify_*` in `fs/native.c`): one overlapped read per watched directory, all
   signalling one manual-reset event, which `notify:fd()` hands to @std.async's poller; like inotify it is only a wake-up (fs.lua
   rescans, so the snapshot semantics are unchanged). The backend is named `notify` there (`inotify` on Linux, `poll` where the system
   has nothing: macOS, whose kqueue sees no change inside the files of a watched directory). A cancelled read is waited for with
   `HasOverlappedIoCompleted`, never with the shared event.
3. **FIFOs on Windows leave a marker.** `fs.mkfifo` still makes a named pipe (a namespace of its own) and now also an empty file with the
   system attribute at the path: `stat` says `fifo` (mode 600) for it, `list` and `exists` see it, `mkfifo` of a taken name is `exists`,
   `fs.fifo` of a file that is not a pipe is `invalid`, and `fs.remove` lets the pipe go and removes the marker. A Windows pipe still
   joins a server end to a client end: one process cannot hear its own writes through two ends (a named skip).
4. **Time on Windows** (`time/native.c`). The C library converts only 1970 to year 3000 and reads the zone from the system's names. The
   calendar is now computed (Howard Hinnant's algorithms, any 64-bit time, negative times included), and the local zone is `TZ` read as
   POSIX does (`EST5EDT`, `<-03>3`, `CET-1CEST,M3.5.0,M10.5.0/3`, `Jn` and `n` rules, no rules meaning the United States'), or, without
   `TZ`, the system's own zone information. The code was compared with glibc over six zones and four billion seconds (gmtime, localtime,
   mktime, timegm: no difference). A reading that happens twice (the end of DST) is the earlier one, and one that never happens (the start)
   is moved forward, as glibc does.
5. **Environment on Windows** (`env/native.c`): the variables are the block Win32 keeps, in UTF-16, where a value may be empty (the C
   library's copy cannot hold one: `_putenv("X=")` removes it), so `get`, `set`, `unset` and `all` use it (`env.lua` reads through
   `core.get` there) and the C library's copy is kept in step. `env.home` and `env.user` fall back to the account's profile directory
   and name when `USERPROFILE` and `USERNAME` are not set (the tests' empty environment). `env.temp_dir` is documented as `%TEMP%` on
   Windows; the tests for it, `env.executable` and `fs.absolute` expect a drive there.
6. **Names that mean something else on Windows are unsafe in an archive.** A backslash is a separator in a file name there, whoever made
   the zip, so `..\evil.txt` leaves the destination: `extract` refuses it (`unsafe`), together with a name that has a colon (a drive or a
   stream), another character Windows reads otherwise, a trailing dot or space, or a device name (`nul.txt`). Elsewhere those are plain
   names (the test says both). `extract`'s root arithmetic works for `C:/`.
7. **Fixed widths and bytes the same everywhere.** `pack`'s `l`/`L` are 8 bytes on every system (`long` is 4 on Windows; the tar reader's
   base-256 times were read through it: the 32-bit mtime). gzip writes OS byte 3 on every system (`deflateSetHeader`; zlib would write
   10 on Windows and 19 on macOS), so a compressed file has the same bytes everywhere. `@std.i18n` writes NaN and infinity as `nan`, `inf`
   and `-inf` on every system (the C library says `-nan(ind)` on Windows).
8. **macOS.** The IPv4 text is parsed strictly (four decimal parts, no leading zero, at most 255) before `inet_pton`, which BSD's and
   macOS's accept in more ways; the IPv6 text is checked for its characters and its IPv4 tail the same way. A datagram's truncation is read
   from `recvmsg`'s `MSG_TRUNC` flag (`recvfrom` does not report the full size there). An unnamed `AF_UNIX` datagram sender is `""` (a leading
   NUL is the abstract namespace only on Linux). A stale Unix socket file is replaced only when a connect of both kinds is refused: BSD
   refuses a connect when the backlog of a **live** listener is full, exactly as it refuses a dead file, but a live listener of the other
   kind answers "wrong type". Measured differences kept as named skips: the root `/` is a sealed read-only volume (`read_only`), the default
   APFS volume is case-insensitive (`B` and `b` are one file), `fs.watch` polls.
9. **The five test files that skipped both systems "until the host port"** (`color`, `log`, `process`, `signal`, `tty`) run on Windows as
   binaries with the Windows luna (`std-windows`), and on macOS through `luna test` in `quick-macos` (their binaries cannot start luna
   there). They found: the pty helper did not build on macOS (`<util.h>`), `/proc/self/fd` (now `/dev/fd`), SIGSYS is 12 there, and on
   Windows what it has not (below).
10. **What remains skipped, and why** (`tests/std/skips.txt`). Windows: symbolic links need a privilege luna does not use (`fs.symlink` is
    `unsupported`); POSIX modes (a file is read-only or not); USR1 and USR2, and INT or TERM sent to a child (`process.kill` is
    `TerminateProcess`); signal numbers and `process.kill(-pid)`; execute permission; passing descriptors; no pty (ConPTY is not wired in);
    AF_UNIX datagrams and the abstract namespace; `lo`; `/proc`; the host name of 127.0.0.1; a refused connect takes 2 s; a 64 MiB `send`
    is taken at once; the reset of a write to a closed connection; a named pipe joins two ends; NTFS is case-insensitive. macOS: no
    `/proc`; `lo0`; abstract sockets; a closed listener answers reset; a sealed root; a case-insensitive volume; `fs.watch` polls; and the
    binary tests that start luna (they run under `luna test` where the five above do).
11. **The terminal tests on macOS** (found by running `tty_test` and `color_test` on the real luna there). The pty helper declares
    `openpty` itself (luna's macOS headers have no `<util.h>`), reaps the command after the master's read ends (macOS ends that read
    first, so the status was never collected: "exit:0" for a program killed by a signal) and asks the master for the terminal's settings
    once the slave is revoked. One test stays skipped there with its measurement: a second write to the master reaches the program 33
    to 47 ms after the first (they are written 5 ms apart), and `read_key` waits 30 ms for the rest of a sequence. The test prints the
    gaps of its reads, so a change shows in its message.

### Results of the fifth stage of 5b

- Run 48444002871 of `ci` on `pipeline` (the commit "test(std,macos): the cut-sequence test is skipped on macOS...") is green on
  Linux (amd64, arm64, rv64), macOS (arm64, amd64) and Windows, with `tests/std/skips.txt` cleaned: no "differs on ..." line and no
  "(to look at)" or "(to fix)" line is left; every line names a concept the system lacks or a measurement.
- Windows `quick-windows`' lsp suite has a rare failure that is not new: a `luna lsp` that ends with code 0 and nothing written within
  0.3 s of its start (4 of 8 recent runs, in a different test each time; the client's message now says what the server wrote). It
  passes on a rerun of the job (`gh run rerun --failed`). Its cause is still unknown; it is the first thing to look at in the beta.
- The five test files that were skipped on both systems run: Windows in `std-windows` (with the Windows luna), macOS through `luna test`
  in `quick-macos`.
- `release.yml` (phase 6) needs nothing new beyond stage 4's list, except that the macOS `verify` job should run the same
  `luna test tests/std/{color,log,process,signal,tty}_test.lua` step as `quick-macos`.

### The lsp flake, solved (2026-12-10)

- The rare failure of `quick-windows`' lsp suite had two causes (internals/specs/luna-lsp.md, decision 17): the test client answering a
  server request after `exit` to a server that had ended with 0 (the server was right), and LuaLS dying or hanging at its start on
  Windows when two LuaLS started together (bee.lua's channels meet in `<TEMP>\bee1.tmp`; each LuaLS now has a temporary directory of its
  own). The suite has two stress tests (`cycles`, `together`) that fail within a few runs without the fix.

## Decisions of phase 6: Lucero, 0.2.0 (2026-12-10)

Lucero is the beta with luna running on macOS and Windows, LuaLS included (the user's one condition). `release.yml` builds, packs and
verifies every host; the release is published only when each verify job passes.

1. **Assets.** Six archives and `SHA256SUMS`: `luna-0.2.0-linux-{amd64,arm64,rv64}.tar.gz`, `luna-0.2.0-macos-{arm64,amd64}.tar.gz` and
   `luna-0.2.0-windows-amd64.zip` (one directory with `luna`/`luna.exe`, `lib/` and `LICENSE`). `scripts/ci/release_pack.sh <tree> <version>
   <platform> <out>` packs all of them (zip `-9` for Windows, names sorted, one time, no extra attributes; reproducible). `sums` demands six lines.
2. **The hosts' jobs.** `dist-host` (a matrix: `macos/arm64`, `macos/amd64`, `windows/amd64`, `timeout-minutes: 350`) takes the release's amd64
   luna and the workspace as `dist` does, makes the lightweight tag, runs `luna task dist -- <target> --jobs 4` and packs. It restores the backend
   objects by prefix with `actions/cache/restore` (the keys of `ci.yml`'s `dist-macos` and `dist-windows`, so a run on a branch is warm) and saves
   none: a release never writes caches. A tag push cannot read a branch's caches, so it starts cold: from the earlier stages about 2.5 hours for
   each macOS target and 2 h 40 for Windows at 4 cores (not measured by the release itself: every dry run so far was warm).
3. **Verify per system, on clean runners.** Linux as before (amd64, arm64, rv64 under qemu) plus the website's `install.sh` on amd64 and arm64.
   `verify-macos` (`macos-latest`, `macos-15-intel`) and `verify-windows` (`windows-latest`) run `scripts/ci/release_verify.sh` (checksum, unpack,
   `luna version` exactly `luna 0.2.0 Lucero (<sha7>)`, an empty channel, `luna run`, `luna build` of a program that runs), the installer, then
   put the archive's luna over the checkout and run the gating suites of `quick-macos`/`quick-windows`: `bridge` (with the Lua 5.1.5 download),
   `lint fmt lsp doc`, `run test tools`, on macOS the five `@std` tests that start luna, on Windows `luna init` + `fmt --check`/`lint`/`doc`/`test`
   in a project and the `deps` suite. `std-windows`' binaries are not repeated: they test @std, which the archive's luna is built from.
4. **The installers are tested for real.** `scripts/ci/release_install.sh` and `release_install.ps1` fetch `install.sh`/`install.ps1` from
   https://lunabox.netlify.app (lunabox.org is not attached yet; `LUNA_INSTALLER_URL` changes it), serve the assets from a local
   `python3 -m http.server` as `LUNA_INSTALL_BASE` (`download/v0.2.0/` with the assets and `SHA256SUMS`, `latest/download/SHA256SUMS`) and install
   into a temporary prefix twice: `--version 0.2.0` and the latest. On Windows each of Windows PowerShell 5.1 and PowerShell 7 runs the
   documented script block form (`-Prefix`, `-Version`, `-NoPath`) and `irm | iex` (options in the environment, stdin empty). In every case
   `luna version` is the release's and `luna run` works from another directory. Result: both installers work as published, unchanged.
   Found on the way (the test's, not the website's): PowerShell 7's `PSModulePath` hides `Get-FileHash` from a child 5.1, so the test gives it its own.
5. **Case-insensitive names.** The Linux targets in `lib/luna/targets/*-linux-musl/usr/include/linux/netfilter*/` have 8 pairs of names that differ
   only in case per target (`xt_DSCP.h`/`xt_dscp.h`, 24 collisions in all). `unzip` stops to ask on them (the first verify-windows failure) and
   PowerShell 7's `Expand-Archive` refuses an existing file; the Windows zip therefore keeps the last of each pair in byte order, which is what an
   extraction in order leaves. The macOS tarball keeps both (tar overwrites silently). Stated in the notes as a limitation.
6. **Notes.** `docs/releases/0.2.0.md`: what is new and the limitations per system, from the results above (Windows: no symbolic links or POSIX
   modes, no USR1/USR2 nor catchable TERM, no descriptor passing so `http.server` workers do not run, no ConPTY, AF_UNIX streams only, a refused
   loopback connect takes about 2 s, the bridge SDK spins without an engine sleep, LuaLS several times slower; macOS: `fs.watch` and LuaLS's
   watcher poll, compiler-rt builtins only, no abstract sockets).

### Results of the dry run (run 48519422215, 2026-12-10, commit 6015ff8, `v0.2.0-dryrun`: nothing published)

- Green end to end. Three runs were needed: the first failed `verify windows-amd64` (the zip's case pairs) and `verify macos-amd64` (one bridge test,
   `the SDK > handles: a sqlite connection...`, "the luna host did not answer"); the second failed the Windows installer test (the `PSModulePath`
   above) and `verify macos-arm64` (the lsp test below).
- Timings (all warm, objects restored from `pipeline`'s caches): plan 0.2, build 3 min, `dist` arm64 7 and rv64 7 min, `dist-host` macos/arm64 4,
  macos/amd64 5, windows/amd64 8 min; verify: Linux 2 to 5 min per group (rv64 `fmt project` 16 min), macos-arm64 6, macos-amd64 17,
  windows-amd64 20 min (PowerShell 5.1's `Expand-Archive` of the 248 MB zip is most of the installer step).
- Assets (artifact sizes): linux-amd64 343 MB, linux-arm64 327 MB, linux-rv64 442 MB, macos-arm64 224 MB, macos-amd64 229 MB, windows-amd64 248 MB.
- Two flakes of macOS seen in these runs, each passing on a rerun, to look at in the beta: the lsp test `a parse error is L1000; diagnostics follow
  the text as it changes` (no diagnostics for the last change, on `macos-latest`; also in CI) and the bridge's sqlite handle test on `macos-15-intel`.
  A failed verify job is re-run with `gh run rerun <id> --failed`.
- The last dry run, **48531796983** (commit bc802f8, whose `ci` run 48525504224 is green), is green end to end after one `gh run rerun --failed`:
  `verify macos-amd64` failed once on `tests/lint/review_test.lua` (`a project with its entry in src/: @std's types reach src/...`: the lint
  suite took 7 minutes on that runner) and passed on the rerun. Its times: build 2 min, `dist` 5 and 5, `dist-host` macos 5 and 5, windows 8,
  verify windows-amd64 18, macos-arm64 8, macos-amd64 25 (first try). The macOS Intel runner is the one to watch: three of the four runs of
  `verify macos-amd64` and `verify macos-arm64` had one failing test that passed again.

### Last fixes before tagging Lucero (2026-12-10)

- **Install docs.** README.md, docs/start/install.md (and its six translations) and the first paragraph of docs/index.md (and its
  translations) now describe 0.2.0 Lucero: the one-line installers (their prefix and version options and variables), the archives
  by name checked against `SHA256SUMS` on Linux, macOS and Windows, and the source build (Linux, through xmake). The primer of `luna --llms` does not
  mention installation, so it did not change.
- **macOS flake: bridge, "the luna host did not answer".** The host made the `connect` FIFO, wrote the token and only then opened the
  FIFO. A client reads the token, opens `connect`, writes its hello and closes it; a FIFO that nobody has open forgets what it held, so
  a hello written in that gap was lost (the host's log had only `serving`, the client waited its 10 s). The host now opens the FIFO
  before the token exists (`host.serve`). No wait was changed.
- **macOS flake: lint, `a project with its entry in src/`.** `luna run` gives the linter 10 s to explain a failure (middleware.lua,
  by design: an error is never held up by its explanation) and on a slow runner a cold LuaLS needs more, so the `found by the linter` line
  was left out. The test now caches the failing file's report first (`luna lint src/lib/helper.lua`), as tests/lint/middleware_test.lua
  already did, so no deadline decides what it sees. The product is unchanged.
- **macOS flake: lsp, `a parse error is L1000; diagnostics follow the text as it changes`.** Not explained by reading: the last change
  gets no diagnostics from LuaLS within 60 s, sometimes. What the code excludes: luna's proxy forwards every publish. To catch it
  with evidence the suite has a stress test (`changes`, the same open/change/change sequence on six servers in a row) and a timeout in
  the client's `diagnostics` now says the end of LuaLS's own log (`Client:luals_log`).
- **Solved (2026-12-10):** a race in LuaLS 3.19.2's diagnostic provider, where an older diagnosis's `clear` closed a newer change's
  diagnosis; luna corrects it from its plugin (`src/luals/fixes.lua`). Evidence, cause, fix and guard: luna-lsp.md, decision 18.
