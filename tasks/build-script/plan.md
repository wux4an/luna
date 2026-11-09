# Plan: `build.lua`

Spec: [`internals/specs/build-script.md`](../../internals/specs/build-script.md).
Simple on purpose: Cargo's hook (one script, run before the build, rerun when
what it read changed) and Deno's permissions. Nothing the spec does not say.

## How it works (the shape every slice builds on)

```
luna build / run / test (project mode)
   │  luna.cmd.build.script.run(project, {target, mode})
   │     rerun check on the stored results ── same inputs? ──→ reuse
   ▼ no
child: luna build --script <request>   (hidden flag, empty environment, cwd = root)
   │  sandbox.lua: the script's own globals (a whitelist), checked io/fs, own require
   │  @std.build: collects modules, files, warnings; records what was read
   ▼
<cache>/script/<root hash>-<triple>-<mode>/{out/, results.lua}
   │  results: modules, files, inputs (kind, key, digest), warnings, error
   ▼
driver: modules → luna run / luna test (package.preload, chunkname @build/<name>.lua)
                  luna build (resolve.program: found before the search path)
        files   → @std.embed "@build/<path>"
        copy    → <root>/.luna/build/ (lint, doc, lsp)
```

- The child is luna itself (`luna build --script <request file>`, hidden): its own
  process and Lua state, so an error or `os.exit` cannot reach the driver. The
  request (a Lua table in a file) carries the driver's environment, the target,
  the mode, the grants and the cache directory: the child's real environment is
  empty, `build.env` reads the request's copy after the permission check.
- The sandbox is a whitelist environment (`setfenv` of the script's chunk and of
  the project modules it requires), never a blacklist: no `getfenv`/`setfenv`
  (a C function's environment is the real `_G`), no `debug`, `package`,
  `loadlib`, bytecode-refusing `load`/`loadstring`, `io`/`os` replaced by
  checked versions, `@std.fs` replaced by a checked one, and only the pure
  `@std` modules can be required.
- Results are plain Lua tables in a text file (`return {...}`), loaded without
  an environment.
- One reading of a build's inputs: `luna.cmd.build.inputs` computes the digest
  of each kind (file, listing, glob, env); the child records with it and the
  driver checks with it, so they cannot disagree.

## Pieces and order

```
S0 spike (LuaLS) ─────────────────────────────────────────────┐
S1 runner ──→ S2 modules and files ──→ S3 reruns ──→ S4 sandbox ──→ S5 permissions ──→ [checkpoint A]
                                                                          │
                                          S6 cc/archive/native/executable ┘──→ S7 run/fetch/install/entry=false
                                                                                       │
                                                       S8 @std.build only in build.lua ┴──→ S9 docs, reproducibility, review
```

0. **S0, spike.** Can luna's LuaLS plugin give `@std.build`'s annotations to the
   build script only (kept out of the `@std` library, resolved by
   `ResolveRequire(uri, name)` for that one file)? Try it by hand on an
   installed LuaLS; record the finding in the spec (decision). If it cannot be
   done, say what can and stop for the user.
1. **S1, the runner.** `[build] script`/`allow` in the schema (`script = false`
   off); `luna.cmd.build.script` (request, child, results, failure with
   `build.lua:line`); `@std.build` with the info fields (`target`, `host`,
   `mode`, `root`, `out`, `package`, `jobs`) and `warn`/`fail`; wired into
   `build`, `run` (project entry) and `test` in project mode; E11xx codes.
2. **S2, generated modules and files.** `build.module`, `build.file`; the
   results reach `luna run`, `luna test` and binaries the same (chunkname
   `@build/<name>.lua`; `@std.embed "@build/…"`); a module that clashes with a
   source module is an error; the copy in `<root>/.luna/build/` read by
   lint, doc and lsp; `luna init`'s `.gitignore`.
3. **S3, reruns.** The child records what the script read (fs reads, listings,
   globs, env, requires, `build.lua`); `build.input(path)`; the driver reuses
   the results unless an input, luna, the target, the mode or `[build]` changed.
4. **S4, the sandbox.** The state of the script as the spec lists it; every
   refusal has a code; determinism (clock, random).
5. **S5, permissions.** `[build] allow`, `--allow-net/run/env/read`, `-A`,
   `--no-prompt` on build/run/test; the Deno prompt on a terminal, refusal
   without one; `build.env` is the first permission in use (`env:<NAME>`).
   `net` and `run` are granted here but have no consumer until S7.
6. **S6** `build.cc`, `archive`, `native`, `executable` with luna's compiler.
7. **S7** `build.run`, `build.fetch`, `build.install`, `entry = false`.
8. **S8** `@std.build` only in the script (runtime, `luna build`, lint) and the
   editor's part from S0.
9. **S9** docs (guide + 6 translations, reference toml/cli + translations,
   `--llms`, AGENTS.md), the reproducibility check, the review.

## Risks

- Sandbox escapes in Lua 5.1: a C function's environment is `_G`
  (`getfenv(print)`), the string metatable, `load` of bytecode, an `@std`
  module that reads files itself (`json.read`-like helpers). Whitelist only,
  audit every module on the list for `@std.fs`/`process`/`env`, one test per
  escape.
- `luna run` must see generated modules in its program state and its threads'
  states: inject at the one preload (`src/cmd/run/run.c`), not per call site.
- The prompt needs the terminal while the driver's `luna test` children have
  none: only the build script's child asks, and it asks before any test runs.
- Strict schema: `allow` entries are validated on load; a typo breaks every
  command (intended, like `[tasks]`).
- Reproducibility: nothing absolute or timed in `.luna/build/` copies or in
  results that reach a binary.

## Checkpoints

- After S0: a finding in the spec (stop if the editor part is impossible).
- After S5: the user tries a tiny `build.lua` (generate a module, read an
  env var with a prompt). Do not start S6 before.
- After S9: every suite, bootstrap (cmd.lua and the runtime change what is embedded).
