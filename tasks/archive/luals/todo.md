# Todo: `luals`

Every task: a failing check first, the suites it touches green
(`sh tests/run.sh luals`, `build` for unit tests), one commit.

- [x] **T1: sources** (scripts/deps.lock)
  - Acceptance: `xmake` fetches the release archive (sha256 checked) into
    `deps/luals-3.19.2/`: the C/C++ of the build, `script/`, `meta/`
    without `meta/3rd/`, every `locale/`, `main.lua`, `LICENSE`; a second
    `xmake` fetches nothing.
  - Verify: a clean `deps/luals-*` refetched; the stamp unchanged on a
    no-op.
- [x] **T2: build for a target** (scripts/xmake/luals.lua, xmake.lua)
  - Acceptance: the source list per OS in one file; `./luna cc`/`c++
    --target <triple>`, `-w`, RTTI only for EmmyLuaCodeStyle; parallel;
    objects rebuilt only when their source, flags or luna change; static
    link, strip; `build/luals/<triple>/lua-language-server`.
  - Verify: the binary answers `--version` with 3.19.2; a no-op `xmake`
    compiles nothing; two builds from different paths are identical.
- [x] **T3: install and the suite** (xmake.lua, tests/luals/, tests/run.sh, tests/README.md)
  - Acceptance: `xmake` mirrors `lib/luna/tools/luals/`; suite `luals`:
    `--version`, `--check` on a fixture reports a planted type error, a
    script run inside the binary formats with `code_format`; all in
    `env -i`.
  - Verify: `sh tests/run.sh luals`.
- [x] **T4: @std for LuaLS** (src/luals/plugin.lua, the library install; the settings are T5's)
  - Acceptance: a fixture with `require("@std.fs")` and `require("std.json")`
    has no undefined-module report; a wrong argument to `fs.read` is
    reported (types known); the project's own modules resolve as in
    `luna run`.
  - Verify: the suite's new cases fail first, then pass.
- [x] **T5: running it from luna** (src/cmd/lib/luals.lua, tests/build/unit/luals_test.lua)
  - Acceptance: finds the install from luna's prefix; `check`, `run_script`;
    `--logpath`/`--metapath` in luna's cache, nothing written in the
    project or the install; the error when it is missing.
  - Verify: unit tests (a fake prefix without the install, a real run).
- [x] **T6: cross** (xmake.lua task `luals`, tests/luals/run.sh cross part)
  - Acceptance: `xmake luals aarch64` and `xmake luals riscv64`; under
    qemu each runs an in-process script that parses, formats and
    diagnoses one file.
  - Verify: `sh tests/run.sh cross` (or `luals` with qemu present).
- [x] Checkpoint (every suite, cross, bootstrap, review)
  - 2026-10-19: every suite green except one std run that stopped after its
    luna test part (log overwritten; not reproduced in two runs since);
    the bootstrap reached the fixed point, and its quick run found that
    the luals suite looked for LuaLS beside $LUNA instead of luna's
    prefix (fixed with a commit of its own).
- [x] **T7: docs** (AGENTS.md, internals/compiler.md, README.md, the spec; plan archived)
  - Acceptance: the companion rule, the layout, the commands, the
    gotchas found; spec status "implemented"; `tasks/luals/` to
    `tasks/archive/luals/`.
