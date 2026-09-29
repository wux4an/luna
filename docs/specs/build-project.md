# Spec: project builds

Status: **implemented**. Map: [`project.md`](project.md) (id `build-project`).
Plan and tasks: `tasks/archive/projects/`.
Extends [`luna-build.md`](luna-build.md).

## Objective

Inside a project, `luna build` and `luna run` need no arguments; one
command builds every configured target; the same sources always give the
same binary; and the build says what it produced.

## Behavior

- **`luna build`** (no entry argument) in a project: entry, output
  directory, optimization and targets from `Luna.toml`; command-line flags
  override them. Outside a project it is an error that suggests
  `luna init` or passing a file. `luna build <file>` keeps working as today.
- **`luna run`** (no argument) in a project runs the entry; arguments after
  `--` go to the program (`luna run -- a b`).
- **Targets:** `--target` can be repeated; `[build] targets` lists them.
  With one target the binary is `<output>/<name>`; with several,
  `<output>/<name>-<os>-<arch>` (`linux-amd64`, `linux-arm64`, `linux-rv64`).
  `-o` is only valid with a single target. Targets are built one after the
  other; each one's compile jobs run in parallel (as today).
- **Reproducible:** the same sources, options and luna give a
  byte-identical binary, whatever the current directory or the path the
  project lives at, in every mode (`debug` included): root-relative
  chunknames ([`project.md`](project.md)), `-ffile-prefix-map` for the
  runtime, native modules and `main.c` in debug information, and no
  timestamps or temporary paths in the output.
- **Report** (stdout, suppressed by `-q`/`--quiet`):

  ```
  built dist/hello (linux/amd64, speed) 262 KB in 0.4 s
    lua: src/main.lua + 3 modules · @std: json, embed · embedded: 5 files, 12 KB
  ```

  One block per target. Warnings still go to stderr with `-q`.

## Testing strategy

`tests/build/build.sh` + `tests/project/build.sh`: project mode from a
subdirectory; flag overrides; outside a project → error; several targets
(names, each runs under qemu); `-o` with several targets → error;
reproducibility (same project built from two copies at different paths and
from different directories → identical hashes, for speed, size and debug);
report content and `-q`; `luna run` in a project with `--` arguments.

## Success criteria

1. `luna build` from any subdirectory builds every configured target.
2. Two builds of the same project from different locations are
   byte-identical in every mode.
3. The report lists binary, target, mode, size, modules and embedded files.

## Decisions

### Taken during implementation

1. **Label** `targets.label(target)` = `<os>-<arch>` with friendly names
   (`linux-amd64`); the report shows it as `linux/amd64`. Repeated targets
   are deduplicated by triple.
2. `main.c` is generated once per build (the bytecode format is the same
   for every accepted target); runtime and native objects per target.
3. **Reproducibility flags**: `-fdebug-compilation-dir=.` on every
   compile, `-ffile-prefix-map=<luna prefix>=luna` for the runtime and
   native modules, `-ffile-prefix-map=<work dir>=.` for `main.c` (the work
   directory contains the PID).
4. The output directory is created when missing (`-o dist/app`
   included). No cache location (`LUNA_CACHE_DIR`, `XDG_CACHE_HOME`,
   `HOME` all unset) is a clean error, not a traceback.
5. **`luna run` finds the project entry in a throwaway Lua state** that
   runs `luna.project.config`, so the program's state never sees luna's
   internal modules loaded for it.
6. Build diagnostics (syntax errors, `@std.embed` declarations) show paths
   as given on the command line; chunknames stay root-relative.
