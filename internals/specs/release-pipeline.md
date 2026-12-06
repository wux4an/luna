# Spec: builds on GitHub, a seed, and releases

Status: **draft** (2026-12-06). read.txt point 6 (6.1–6.4). Release names: the user chose "words of the sky"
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
   - The Dockerfile and `scripts/gen0/build.sh` are removed.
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
