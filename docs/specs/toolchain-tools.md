# Spec: toolchain tools and compiler-rt runtimes

Status: **implemented**. Plan and tasks: `tasks/archive/toolchain-tools/`.

## Objective

Make `luna` a complete C/C++ toolchain for compiling third-party projects
with their own build systems (Make, CMake, xmake), without using any
host tool. Today `luna cc`/`c++` compile and link, but these are
missing:

- **binutils-like tools.** Build systems call `ar` and
  `ranlib` for static libraries, and `strip`/`objcopy` when
  installing. Our own tests use the host's `readelf`.
- **compiler-rt runtimes.** The bundles only carry `builtins`, so
  `-fsanitize=…`, `--coverage` and `-fprofile-instr-generate` fail.

Reference: `zig`'s "drop-in" commands (`ar`, `ranlib`, `objcopy`,
`cc`, `c++`). Luna adds `strip`, `nm` and `readelf`, which the tests
need in order not to depend on the host.

## Scope

**In:**

| Command | Implementation | Notes |
|---|---|---|
| `luna ar` | `llvm_ar_main` | GNU ar: `rcs`, `t`, `x`, … |
| `luna ranlib` | `llvm_ar_main` (ranlib mode by argv[0]) | |
| `luna objcopy` | `llvm_objcopy_main` | |
| `luna strip` | `llvm_objcopy_main` (strip mode by argv[0]) | |
| `luna nm` | `llvm_nm_main` | |
| `luna readelf` | `llvm_readobj_main` (GNU mode by argv[0]) | |

- Each one also works by invoking `luna` under that name (a symlink
  `ar`, `ranlib`, …), like `clang`/`cc`: CMake and others need a path
  to an executable, not a command with arguments.
- compiler-rt runtimes in every target bundle: all the ones Alpine
  publishes for that architecture.
- `luna --help` separates Luna's commands from the drop-in tools,
  like `zig -h`.

**Out:**

- `objdump`: it uses `LLVMDebuginfod`, which in Alpine's LLVM requires curl
  (and with it OpenSSL, nghttp2, …) in a static binary. `readelf` and `nm`
  cover inspection; disassembly is lost. To be revisited later.
- `dlltool`, `lib`, `rc` (Windows): they come with the Windows target.
- `libomp` (OpenMP): when it is needed.
- ASan, TSan, MSan in static binaries: LLVM does not support them on Linux; the
  error is documented, no workaround is attempted.

## Behavior

- The tools accept exactly the arguments of their LLVM
  counterpart (which in turn follows GNU binutils): `luna ar rcs libx.a a.o`,
  `luna strip -o out in`, `luna readelf -h x`, etc.
- They handle every architecture LLVM handles, regardless of the host
  (`luna readelf` of an aarch64 binary works on x86_64).
- Exit code and error messages: those of the LLVM tool.

## Technical design

- **LLVM sources unchanged**, like `cc1_main.cpp`: the `.cpp`, `.h` and
  `.td` files of `llvm/tools/llvm-{ar,objcopy,nm,readobj}` from the same `llvm-tag`
  are compiled unchanged from gen 0's LLVM clone (`LUNA_LLVM_SRC`), whose
  sparse checkout includes them.
- Their `main`s are LLVM's "llvm-driver" interface
  (`int llvm_<tool>_main(int, char **, const llvm::ToolContext &)`), designed
  precisely for multicall binaries.
- **TableGen in gen 0**: the options of `objcopy`, `nm` and `readobj` are
  generated with `llvm-tblgen -gen-opt-parser-defs` in the container, like
  LLD. Each tool compiles with its own `.inc` directory (several of them
  generate an `Opts.inc`).
- They go in the backend (`libluna_backend.a`): the `ld -r` already takes only the
  LLVM members that are used.
- Dispatch in `luna_backend_main()` (subcommand and program name). The
  C API does not change: the tools are exposed as subcommands.
- **compiler-rt**: `scripts/target.sh` copies every
  `libclang_rt.<x>-<arch>.a` with the per-target name the driver looks for
  (`lib/<triple>/libclang_rt.<x>.a`). Each bundle's stamp includes the
  hash of `target.sh`, so a change in the script regenerates the bundles.

## Testing strategy

`tests/compiler/tools.sh`, with an empty environment:

- `ar rcs` builds a library that links and the program runs;
  `ar rc` + `ranlib` too; `ar t` lists the members.
- `nm` shows the defined symbol of an object.
- `strip` shrinks the binary and it no longer has `.symtab`; `objcopy
  --strip-debug` removes the `.debug_*` sections.
- `readelf -h` reports the right machine for x86_64 and, if there are bundles,
  aarch64 and riscv64.
- Each tool works when invoked through a symlink with its name.
- UBSan detects an overflow at runtime; `--coverage` writes the `.gcda`;
  `-fprofile-instr-generate` writes the `.profraw`; static ASan gives a
  clear error.
- The existing tests stop using the host's `readelf` and `od`.

Everything goes into `xmake smoke`; `xmake bootstrap` stays at the fixed point.

## Success criteria

1. A static library built with `luna ar` links and works.
2. `strip`, `objcopy`, `nm` and `readelf` work on binaries of the three
   targets.
3. UBSan, coverage and profiling work in static binaries.
4. No test uses host tools.
5. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. `objdump` left out (see Scope): curl does not go into luna for a feature
   that can be added later.
2. `nm` and `readelf`, which Zig does not ship, go in so that the tests do not
   depend on the host.

### Taken during implementation

3. **Sanitizers that need the dynamic loader are rejected in the
   driver**, before linking, with a message of its own (`address`, `hwaddress`,
   `thread`, `memory`, `leak`, `dataflow`, `type`, `realtime`, `fuzzer`,
   `-fmemory-profile`). Without that they failed in LLD with undefined symbols, or
   linked a broken binary. With `-c` they compile: the object may go to another
   toolchain.
4. **TableGen as an xmake rule** (`llvm.tablegen`, `before_buildcmd_file`)
   with dependencies on every `.td` of the tool, since they include each
   other. The `.td` files that are only included (`CommonOpts.td`) do not generate
   an `.inc` of their own.
5. **`luna --help` written by hand**, not with argparse: zig's format (two
   groups) does not fit argparse's, and at the top level there are only
   `-h` and `-V`. `luna help` and `luna version` are aliases, as in zig. A
   test compares the drop-in list of the help with the tools that
   answer.
6. Growth of luna: 242 MB → 260 MB (`ar` ~1 MB, `objcopy` ~12 MB,
   `nm` + `readelf` ~4 MB).
