# Spec: projects (`Luna.toml`)

Status: **implemented**. Plan and tasks: `tasks/archive/projects/`.

## Capability map

| id | Responsibility | Depends on | Spec |
|---|---|---|---|
| `std-toml` | `@std.toml`: TOML 1.1 decoding (tomlc17), used by luna and by programs | std-core | [`std-toml.md`](std-toml.md) |
| `project` | `Luna.toml` schema and validation, project root discovery, root-relative chunknames | std-toml | this one |
| `luna-init` | `luna init [dir]`: a ready-to-work project, safe by default, native `git init` | project | [`luna-init.md`](luna-init.md) |
| `build-project` | `luna build`/`luna run` without arguments, several targets, reproducible binaries, build report | project | [`build-project.md`](build-project.md) |
| `test-robust` | `luna test` in projects, failure summary, `-j`, timeouts | project | [`test-robust.md`](test-robust.md) |

Order: std-toml → project → luna-init, build-project, test-robust.

**Out of this round:** `--watch` (run and test, together), dependencies
(`luna add`, `luna tidy`, `Luna.lock`), `luna task`, project templates
(`npx create-…` style, with the ecosystem).

## Objective (project)

A directory with a `Luna.toml` is a project. From anywhere inside it,
`luna build`, `luna run` and `luna test` without arguments do the right
thing, driven by a small, validated configuration. The prototype had no
root discovery (everything was relative to the current directory), a
hard-coded entry and no `[build]` section; this replaces it.

## `Luna.toml`

```toml
[package]
name = "hello"            # required: [a-z][a-z0-9_-]*, at most 64 characters
version = "0.1.0"         # required: MAJOR.MINOR.PATCH, optional -pre/+build
description = "..."       # optional

[build]                   # optional; defaults shown
entry = "src/main.lua"
output = "dist"           # directory of the binaries
optimize = "speed"        # speed | size | debug
targets = []              # os/arch list; empty = the host

[test]                    # optional; defaults shown
paths = ["tests", "src"]  # where luna test looks (test_*.lua, *_test.lua)
timeout = 60              # seconds per file; 0 = none
jobs = 0                  # files in parallel; 0 = the number of cores
```

- Parsed with `@std.toml`. A syntax error is `Luna.toml:<line>: <message>`.
- **Strict:** unknown tables or keys, wrong types and invalid values are
  errors that name the key (`Luna.toml: build.targe: unknown key`,
  `Luna.toml: build.optimize: must be speed, size or debug`). A typo never
  silently falls back to a default.
- Paths in `Luna.toml` are relative to the project root, clean (no `..`
  escaping the root) and use `/`.

## Behavior

- **Root discovery:** from the current directory upwards, the first
  directory with a `Luna.toml` is the root; stop at `/`. No `Luna.toml` → no
  project (commands keep their single-file behavior).
- **Chunknames** (what tracebacks and `@std.embed` show and key on) are
  relative to the project root in project mode (`src/util.lua`), and to the
  entry's directory for a single file; the same in `luna run`, `luna test`
  and binaries, whatever the current directory. That is what makes
  binaries reproducible and errors identical in every mode.
- The configuration is read by `luna.project` (embedded Lua, like the
  pipelines), shared by build, run, test and init.

## Testing strategy

- Unit (`tests/project/unit/`): parsing and validation of every key
  (defaults, unknown keys, wrong types, invalid names/versions/targets,
  paths escaping the root), root discovery from nested directories.
- Integration through the commands' own tests (init, build, test).

## Boundaries

- **Always:** report configuration errors with the key (and line when
  syntax); resolve paths from the root, never from the current directory.
- **Never:** guess a default for an invalid value; read files outside the
  root because of a configured path.

## Success criteria

1. Every command finds the project from any subdirectory.
2. Every invalid `Luna.toml` fails with an error that names the problem.
3. Chunknames are root-relative in every mode.

## Decisions

1. Strict schema (unknown keys are errors).
2. `dist/<name>` for binaries (`dist/<name>-<os>-<arch>` with several targets).
3. Root-relative chunknames in project mode, entry-relative for single files.

### Taken during implementation

4. **The root is searched from the entry's directory**, not the current
   one, when there is an entry (`luna run file.lua`, each `luna test`
   file, `luna build file.lua`): the chunknames of a file never depend on
   where it is run from. Commands without an entry start from the current
   directory.
5. **One root finder, in C** (`luna_runtime_find_root` in
   `src/runtime/runtime.c`), exposed to Lua as `luna.internal.find_root`:
   `luna run`, the test child and `luna.cmd.lib.config` cannot disagree.
6. **Root-relative loading is a `package.loaders[2]` replacement**
   (`luna_runtime_use_root`) that searches `package.path` and names chunks
   relative to the root, which it keeps in the registry (`luna.root`);
   `@std.embed`'s disk mode resolves files from there.
7. **Semantic errors carry no line**: `@std.toml` returns plain tables, so
   schema errors name the key (`Luna.toml: build.targe: unknown key`); only
   syntax errors have `Luna.toml:<line>:`.
8. Paths shown to the user (reports, test headers, errors) are relative to
   the current directory (`luna.cmd.lib.paths.from_cwd`), `../` included.
