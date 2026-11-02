# Plan: luna's CLI on @std.cli, in src/cmd/

Spec: [internals/specs/luna-cli.md](../../../internals/specs/luna-cli.md).

1. **@std.cli themes** — colored help and errors (default theme: the Go
   prototype's look), `section` titles as written, `epilog`,
   `app:test{colors}`. Tests in tests/std/cli_test.lua.
2. **src/cmd/ layout** — move the pipelines (src/build, src/test,
   src/run, src/project) and the C entry into src/cmd/<command>/ and
   src/cmd/lib/; embed every src/cmd/**.lua as luna.cmd.<path>; rename
   every require, test and doc. No behavior change.
3. **luna on @std.cli** — src/cmd/luna.lua (the app and theme), each
   command module returns its cli.command and runs its pipeline with
   parsed options; main.c: backend, the run fast path, the app; the old
   argument parsers go. Tests updated for @std.cli's messages and codes.
4. **Docs** — AGENTS.md (layout, conventions, gotchas), README, specs.

Checkpoint after 3 and at the end: `sh tests/run.sh all`, `xmake bootstrap`.
