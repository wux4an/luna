# Plan: dependencies (`luna add`, `luna tidy`, `Luna.lock`)

Spec: [`internals/specs/dependencies.md`](../../internals/specs/dependencies.md).
Build exactly what it says; a decision taken while implementing goes into the
spec's Decisions.

## Shape

```
luna add / luna tidy
   │ manifest.lua  Luna.toml [dependencies] (read; rewrite that table only)
   │ scan.lua      the project's requires (bytecode, as build's resolve)
   ▼
resolve.lua (pure): requirements + lock + available versions → graph or E1204/E1205
   │   versions come from git.lua (smart HTTP refs)
   ▼
fetch.lua: download (HTTPS) → @std.archive extract into <cache>/deps/tmp → tree.lua h1: → rename to <cache>/deps/<hash>/
   │   modules.lua: package → {require name = file} (Luna.toml's modules, src/lua/lib, or the root)
   ▼
lock.lua writes Luna.lock; project.lua mirrors .luna/deps/ (+ path)
   ▼
run / test / build: resolve looks in the project, then the lock's modules, then @std
lint / lsp / doc: .luna/deps/ as a LuaLS library
```

- The source is behind one small interface (`versions(name)`,
  `fetch(name, version) → tree dir`, `requires(tree) → requirements`), so the
  resolver and the tests never touch the network.
- Tests use an @std.http server playing github.com (refs + codeload archives);
  how luna is pointed at it (a variable honoured only when
  set together with the test cache, or only in a test build) is decided in D1
  and recorded in the spec.
- Dependencies are git repositories only, fetched over HTTPS.

## Slices and order

```
D1 names, versions, requirements (pure) ──→ D2 resolve (pure) ──→ D3 lock + manifest rewrite
        ──→ D4 tree hash + fetch + cache ──→ D5 git source
        ──→ D6 luna add ──→ D7 run/test/build find dependencies (+ .luna/deps, fast path)  ──→ [checkpoint A]
        ──→ D8 luna tidy (+ --check) ──→ D9 LuaLS (lint/lsp/doc)
        ──→ D10 dependencies' build.lua
        ──→ D11 docs, reproducibility, review
```

1. **D1** `src/cmd/deps/names.lua` (git names), git versions over
   @std.semver with caret requirements; `[dependencies]` and
   `[package] modules` in the config schema (E0603/E0606, E1201). Codes
   E1201–E1215 in `src/cmd/diagnostics/codes/e12.lua`.
2. **D2** `resolve.lua`: one version per package, keep the locked one, else
   the highest; conflicts with who wants what; module names twice.
3. **D3** `lock.lua` (TOML, sorted, stable bytes, `version = 1`, E1203) and
   `manifest.lua` (rewrite only `[dependencies]`: sorted, comments on entry
   lines kept, E1206 for inline/dotted forms).
4. **D4** `tree.lua` (h1: dirhash, Go's test vectors), `fetch.lua` (HTTPS
   only, limits, extract with @std.archive into a temporary, hash, rename;
   read-only cache dir), `--offline`/`LUNA_OFFLINE` (E1207), E1209.
5. **D5** `git.lua`: pkt-line refs (peeled tags), archive URLs for
   GitHub, GitLab, Forgejo/Gitea/Codeberg, sourcehut; E1208 for others;
   modules of a git package (Luna.toml `modules`, src/lua/lib, the root).
6. **D6** `src/cmd/add/add.lua`: names → write `[dependencies]` → resolve →
   fetch → lock → `.luna/deps/`; `@latest`, `@<version>`, `@<commit>`;
   suggestions for a bare name; the change list.
7. **D7** `luna run`/`test`/`build` resolve modules of the lock (build's
   resolve, the runtime's search and the fast path through `.luna/deps/path`),
   fetching what is missing; `luna init`'s `.gitignore` already has `.luna/`.
   **Checkpoint A: stop, the user tries `luna add` of a git library.**
8. **D8** `src/cmd/tidy/tidy.lua` with `scan.lua` (shared with build's
   resolve: one reading of requires), steps 1–5 of the spec, `--check`.
9. **D9** `.luna/deps/` as a LuaLS library in `luna.cmd.lib.luals`
   (lint, lsp, doc), dependency diagnostics never reported.
10. **D10** a dependency's `build.lua`: run before its dependent's, prompts
    in its name, the root's `[build] allow` not applied to it. C modules of
    dependencies come from here (`build.cc`, `build.native`).
11. **D11** guide `docs/guides/dependencies.md` (+6 translations),
    docs/reference (toml, cli) (+6), `luna --llms`, AGENTS.md (table,
    layout, gotchas), roadmap; reproducibility (same lock, empty cache,
    another path: same binary bytes); every suite touched; adversarial
    review of fetch/extract.

## Rules for whoever implements

- TDD per slice; commit per slice (Conventional Commits, English, the
  Co-Authored-By line); never push; never commit the user's untracked files.
- Every message `t("…")` with six translations; every failure a code.
- No hyphenated names in code, commands, flags, keys or task names.
- Tests: empty environment, no internet, loopback servers only.
- Heavy commands under `taskset -c 1-3 nice -n 10`; rebuild with
  `flock /tmp/luna-xmake.lock taskset -c 1-3 nice -n 10 xmake`.
