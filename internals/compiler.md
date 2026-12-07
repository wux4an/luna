# Luna compiler architecture

## Core idea

Luna is a real C/C++ compiler, based on **embedded** Clang/LLVM/LLD, that
ships as a single static executable and depends on nothing from the host
system: no linkers, no dynamic libc, no installed toolchains.

It is organized in two layers separated by a **stable C API**:

```text
frontend (C, Lua)                 ← recompiled in every generation
  CLI: luna cc / luna c++ / luna build ...
  Lua runtime + bindings
        |
        | stable C API (luna_backend.h)
        v
backend (C++, built only once)
  libluna_backend.a
    +-- Clang driver + cc1
    +-- LLVM (codegen)
    +-- LLD (ELF; COFF/Mach-O/Wasm later)
```

Lua orchestrates (target configuration, builds, cache); the backend compiles
and links. No C++ type crosses the boundary.

In the repo:

```text
src/backend/          C++ backend + C API (luna_backend.h); clang/ = Clang's cc1, unchanged
src/cmd/main.c            luna's CLI: dispatches to the compiler and to the subcommands
src/std/              @std.* modules (today @std.cc)
scripts/gen0/         gen 0 Alpine container (Dockerfile + build.sh)
scripts/target.sh     target bundles from Alpine packages
tests/compiler/       compiler tests (xmake smoke)
tests/run/            tests of luna run and @std.cc
deps/                 Lua 5.1.5 and argparse (fetched: scripts/deps.lock), compiled by luna itself
```

Usage (the host only needs `xmake` and `docker`):

```text
xmake                  builds ./luna
xmake bundle <arch>    installs the <arch>-linux-musl target (aarch64, riscv64, ...)
xmake smoke            tests
xmake bootstrap        self-hosting: gen 1 -> gen 2 -> gen 3, checks gen 2 == gen 3
```

## Backend: built once, reused forever

The backend is the only part written in C++, because the Clang/LLD API is
C++. It is built in **generation 0** and afterwards treated as a binary
artifact: the following generations link it, they never recompile it.

An important consequence: **the self-hosting path only compiles C**. Luna
recompiles its frontend (C) and links it against `libluna_backend.a`. Luna
does not need to be able to compile LLVM.

This is a rule of the *bootstrap*, not of the *product*: for the user, Luna
compiles C and C++ alike.

### Where LLVM comes from

The backend and the host must share the libc and the C++ standard library.
The options evaluated:

| Option | Result |
|---|---|
| Ubuntu prebuilt (`awakecoding/llvm-prebuilt`) | **Discarded.** Built against glibc + libstdc++ (`std::__cxx11`, `__memcpy_chk`, `__libc_single_threaded`): it does not link with musl. |
| Building LLVM from scratch locally | **Discarded.** The development hardware (Ryzen 3 3250U, 5.7 GB RAM, little disk) cannot take it. |
| `nixpkgs#pkgsStatic.llvmPackages_22` | **Discarded.** Not in the binary cache: it builds from scratch. |
| **Alpine `llvm22-static` + `clang22-static`** | **Chosen.** Static LLVM/Clang 22 (Alpine v3.24), built against musl. |

Alpine does not publish a static LLD (only `.so`), so **LLD is built
locally**, inside an Alpine container and against Alpine's LLVM. It is
cheap compared with LLVM (only `lldELF` + `lldCommon` for now).

The backend therefore uses **musl + libstdc++ (from Alpine)**. That only
affects the host; user programs use the libc++ of their target bundle.

### Pinned versions: `scripts/alpine.lock`

Alpine branch, LLVM tag and the exact version of every package, for both gen 0
(`Dockerfile`) and the target bundles (`target.sh`). It uses a **stable**
branch (v3.24) and not edge: edge deletes old versions and moves per
architecture (at one point libc++ was at 23.1.2 on x86_64 and at 23.1.1 on
aarch64). On v3.24 the whole toolchain is at 22.1.3, just like Clang.

If Alpine stops serving a pinned version, `target.sh` fails with an explicit
message instead of silently switching versions. The `.apk` files stay in
`.downloads/alpine/`, so regenerating a bundle needs no network.

When the lock changes, gen 0 detects it (hash in `build/`) and regenerates
LLD, the host bundle, the headers and the bundles; those of other
architectures are reinstalled with `xmake bundle <arch>`. Clang's and the LLVM
tools' sources come from gen 0's clone of the new `llvm-tag`: nothing to copy.

**Future improvement (after V1):** a CI job (e.g. GitHub Actions) that builds LLVM +
Clang + LLD for musl with libc++ and **only the needed backends** (X86,
AArch64, RISCV, WebAssembly), and publishes it as a release. It would shrink
the binary a lot (today `InitializeAllTargets` links every backend).

## Backend C API

The API takes `argv`-style arguments, just like the regular `clang`. That way
the ABI stays minimal (only strings) and any new Clang flag works without
changing it.

Current API (`src/backend/luna_backend.h`):

```c
unsigned luna_backend_api_version(void);

/* Dispatches if the invocation belongs to the compiler or to a tool: the
 * cc/c++/ar/ranlib/objcopy/strip/nm/readelf subcommands, internal jobs, or
 * the binary invoked under one of those names or clang/clang++ (symlink). */
int luna_backend_main(int argc, const char *const *argv, int *handled);

/* Full Clang driver. argv[0] = "cc" | "c++". */
int luna_cc(int argc, const char *const *argv);

/* A job of Clang's frontend. argv[0] = "-cc1" | "-cc1as". */
int luna_cc1(int argc, const char *const *argv);

/* Embedded LLD. argv[0] picks the format, as in lld: "ld.lld" (ELF);
 * later "lld-link" (COFF), "ld64.lld" (Mach-O), "wasm-ld". */
int luna_link(int argc, const char *const *argv);

/* Install prefix (the one containing lib/luna): the same search the
 * driver uses for the target bundles. */
const char *luna_backend_prefix(void);
```

Today diagnostics go to stderr and there is no state between calls, so no
handle is needed. When the Lua binding needs to capture diagnostics, an
opaque `luna_backend` (`create`/`destroy`/`diagnostics`) is added without
breaking these functions.

### Drop-in tools

`luna ar`, `ranlib`, `objcopy`, `strip`, `nm` and `readelf` are LLVM's
tools (`llvm-ar`, `llvm-objcopy`, `llvm-nm`, `llvm-readobj`), compiled
unchanged from gen 0's clone of the same `llvm-tag` (`LUNA_LLVM_SRC`).
They do not go through the C API: `luna_backend_main()`
dispatches them by subcommand or by program name (`src/backend/tools.cpp`).

- They are entered through their "llvm-driver" `main`
  (`int llvm_<tool>_main(int, char **, const llvm::ToolContext &)`), the
  interface LLVM uses for its own multicall binary. `argv[0]` picks the
  mode, as in LLVM: `ranlib` in `llvm-ar`, `strip` in `llvm-objcopy`,
  `readelf` in `llvm-readobj`.
- Their options are `.td` files: the `llvm.tablegen` rule in `xmake.lua`
  turns them into `.inc` with the image's `llvm-tblgen`, in gen 0, into
  `build/gen0/tblgen/<tool>/`. Each tool compiles with its own
  directory (`nm` and `readobj` both generate an `Opts.inc`).
- They go into `libluna_backend.a`, which already includes every
  `libLLVM*.a`: the `ld -r` takes only the members that are used.
- `objdump` is left out: `LLVMDebuginfod` requires curl in Alpine's LLVM.

`luna --help` separates, like `zig -h`, Luna's commands from these tools
and `cc`/`c++`.

### From Lua: `@std.cc`

The API mirrored 1:1, argv-style:

```lua
local cc = require("@std.cc")
local code = cc.run({"cc", "-O2", "main.c", "-o", "main"})  -- exit code
```

`cc.run` launches `luna` as a separate process (like the `-cc1` jobs): LLVM
has global state and it is better not to reset it inside a long-lived
interpreter. The more convenient APIs are built on top, in Lua.

Rules: opaque handles, `NUL`-terminated strings, integer error codes, no
exceptions and no C++ types at the boundary.

## Job execution

`luna cc` uses `clang::driver::Driver` inside the process to turn the user's
flags into jobs, just like `clang`:

- **`-cc1`/`-cc1as` jobs:** Luna **re-executes itself**
  (`<luna> -cc1 ...`), as `clang` and `zig cc` do. Their entry points are
  `cc1_main.cpp`/`cc1as_main.cpp`, compiled unchanged from Clang's sources
  (gen 0's LLVM clone), so they behave exactly like Clang.
- **Link job:** the driver points it to `--ld-path` (`luna` itself) and
  prepends `ld.lld`, which dispatches to the embedded LLD.

The compiler never runs any binary other than itself. (luna's language
tools run one companion, LuaLS, which luna compiles itself from pinned
sources and installs beside it: internals/specs/luals.md. Nothing from the
host is ever run.)

Re-executing itself **isolates** crashes and LLVM's global state, but does
not parallelize: Clang's driver runs the jobs in sequence. Parallelism
comes from the build system (`make -j`, xmake) or, later on, from `luna build`
launching several independent `-cc1` at once.

## Host/target separation

Copied from Zig. Everything is looked up relative to the executable, so the
install can be moved:

```text
luna                                  host: frontend + backend, static musl + libstdc++
lib/clang/22/include/                 Clang's internal headers (the compiler's, not the target's)
lib/clang/22/lib/<triple>/            compiler-rt of the target (builtins, crtbegin/crtend)
lib/luna/targets/<triple>/
  usr/include, usr/lib                standard sysroot: musl, libc++ (+abi), libunwind
  luna.cfg                            driver defaults for that target
```

LLVM/Clang/LLD belong to the host and **never** go into a target bundle.

Target bundles use a **standard sysroot layout**. That way Clang's driver
computes the include paths and the right link line by itself. Luna has no
hand-written link lines.

The defaults (`--sysroot`, `-resource-dir`, `-rtlib=compiler-rt`,
`-unwindlib=libunwind`, `-stdlib=libc++`, `-fuse-ld=lld`, `--ld-path`,
`-static`) go in `luna.cfg`, a Clang config file. If they went in argv,
Clang would warn "argument unused" on every `-c`; from a config it does not.
`<CFGDIR>` makes them relative to the bundle.

### Where the bundles come from

**Linux (musl):** from Alpine's packages for each architecture
(`musl-dev`, `linux-headers`, `fortify-headers`, `libc++-dev/-static`,
`llvm-libunwind-dev/-static`, `compiler-rt`), with `xmake bundle <arch>`
(`scripts/target.sh`). Files are only downloaded and extracted: nothing is
installed or emulated, so it works the same for x86_64, aarch64, riscv64, etc.
libc++abi is merged into `libc++.a`, as in standard static installs of
LLVM, because the driver only passes `-lc++`.

A detail to keep in mind: the driver is Alpine's, with its patches (it
adds `usr/include/fortify` and `-lssp_nonshared`). Alpine's packages cover
both.

Zig is no longer used. **macOS** will copy Zig's approach: libSystem headers
and packaged `.tbd` stubs, linked with LLD's Mach-O driver, without Apple's
SDK. **Windows** will need mingw-w64 and LLD's COFF driver.

**Later on:** package the libc *sources* (as Zig does) and have Luna
compile each target's crt/libc on demand, with a cache.

## Generations and self-hosting

```text
gen 0  the seed (scripts/seed.lock: a release, checked by sha256) is the compiler:
       build/gen0/luna (clang, clang++ symlinks for xmake), with the seed's
       target bundles and Clang files in lib/; `luna task backend` of that luna
       makes the host bundle (libluna_backend.a) from Alpine's packages and
       LLVM's sources. No docker.
       (From nothing, `--gen0=docker` / `luna task gen0 -- --docker`: Alpine
       container, LLD built, the host bundle, gcc compiles
       src/backend/gen0_main.c -> build/gen0/luna, compiler only, no Lua.)

gen 1  xmake, with the `luna` toolchain = build/gen0/clang, compiles the
       full luna (CLI + Lua + @std) and links it with the host bundle -> ./luna

gen 2  ./luna compiles the same sources                -> luna gen 3
```

On the host, xmake cannot fall back to the system compiler: the `on_check`
of the `luna` toolchain builds gen 0 if it is missing, and fails otherwise.

The seed solves the "who compiles the first luna" question once, in public: Alba's
sources are in the repository at the commit `scripts/seed.lock` names, and docker's
gen 0 stays as the way to build luna with no earlier luna at all. A weekly workflow
builds luna both ways, linked with the same backend, and requires gen 2 of both to
be the same bytes: the seed path and the from-nothing path agree, so nothing
descends from the seed alone (internals/specs/release-pipeline.md, phase 5).

The **host bundle** (`lib/luna/host/<triple>/`) is what any generation
needs to link a new Luna:

- `libluna_backend.a`: a single relocatable object (`ld -r`) with the C++
  backend and **only** the LLVM/Clang/LLD members it uses (~500 MB, instead of
  ~2.5 GB of full libs).
- `libstdc++.a`, `libz.a`, `libzstd.a` from Alpine.
- musl, libunwind and compiler-rt come from the host's regular target bundle.

Gen 0 and gen 1 already link this way, so the host bundle is validated from
the start. `xmake bootstrap` takes the sources and flags of the `luna`
target in `xmake.lua` and uses neither docker nor anything from the system.

Detail: `-l:libstdc++.a` has to be passed, not `-lstdc++`, because Clang's
driver rewrites `-lstdc++` to the configured stdlib (libc++).

**Self-hosting criterion: gen 2 and gen 3 are identical byte for byte.** That
proves the chain is reproducible and depends on nothing external.
Met: the hash is the same between gen 2 and gen 3, and across runs too.

## Success criteria

- `luna` is a static musl executable, with no dynamic interpreter and no `.so`.
- `luna cc` / `luna c++` accept Clang's regular flags and several files.
- Luna produces static executables for the chosen target without running
  any external binary.
- Switching target bundles allows cross-compiling without rebuilding the backend.
- Gen 2 == gen 3 byte for byte, with no external zig, Clang or LLD.
- The C API is the only boundary between the frontend and the backend.

## Work plan

1. ✅ **Gen 0 backend:** Alpine container, LLD built locally, static musl
   `luna`.
2. ✅ **Target bundles + Clang driver:** `luna cc`/`luna c++` with regular
   flags, several files, `-c`, assembler; Linux-musl bundles for any
   Alpine arch (tested on x86_64, aarch64 and riscv64 with qemu).
   Tests: `xmake smoke`.
3. ✅ **C API + Lua binding:** the compiler lives in `luna-c`, which is compiled
   with luna itself; `luna run` + `@std.cc`; `luna build` uses it to
   compile the runtime and link the binaries (`internals/specs/luna-build.md`).
4. ✅ **Self-hosting:** gen 1 → gen 2 → gen 3 with a fixed-point check
   (`xmake bootstrap`).
5. **More targets:** Windows (COFF, brings libxml2 back), macOS, Wasm; LLVM with
   libc++ and reduced backends built in CI.
