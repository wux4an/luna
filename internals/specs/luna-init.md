# Spec: `luna init`

Status: **implemented**. Map: [`project.md`](project.md) (id `luna-init`).
Plan and tasks: `tasks/archive/projects/`.

## Objective

`luna init` creates a project that works immediately: `luna run`,
`luna build` and `luna test` succeed right after it, and it never destroys
anything that already exists.

## Command

```
luna init [dir] [--name <name>] [--no-git]
```

- `dir` defaults to `.`; it is created if missing.
- The package name defaults to the directory's name; it must match
  `[a-z][a-z0-9_-]*` (≤ 64). An invalid default suggests `--name`.
- **Never overwrites:** if any file it would create exists, nothing is
  written and every conflict is listed. A non-empty directory without
  conflicts is fine (adding Luna to an existing repo).
- Inside an existing project (a `Luna.toml` in `dir` or above) it refuses.
- **git:** unless `--no-git` or `dir` is already inside a git work tree (a
  `.git` in it or above), it creates an empty repository **natively**:
  `.git/` with `HEAD` (`ref: refs/heads/main`), `config`, `description`,
  `info/exclude`, `objects/{info,pack}` and `refs/{heads,tags}`, exactly
  what `git init` writes. Luna never runs git.

## Files created

```
Luna.toml          [package] name/version, the `check` task and its parts, a commented [build] section
README.md          name, how to run, build and test
.gitignore         dist/
.luarc.json        Lua 5.1 for LuaLS
src/main.lua       uses src/greet.lua, reads arg
src/greet.lua      a small module with LuaLS annotations
tests/greet_test.lua   @std.test tests that pass
```

The name only appears where it is safe (it is validated), so the
templates need no escaping.

## Output

The files created (relative paths) and the next steps (`cd <dir>`,
`luna run`, `luna test`, `luna build`). Exit code 0; 1 with a message on
any error.

## Testing strategy

`tests/project/init.sh` (empty environment): a fresh directory; the
created project runs, tests and builds; name validation and `--name`;
conflicts are listed and nothing is written; nested-project refusal;
native `.git` layout (and not created inside an existing repo or with
`--no-git`); init in a non-empty directory without conflicts.

## Success criteria

1. `luna init app && cd app && luna test && luna build && ./dist/app`
   works with an empty environment.
2. No existing file is ever modified.
3. The `.git` directory is a valid empty repository.

## Decisions

### Taken during implementation

1. **Everything is checked before anything is written**: name, nesting,
   conflicts; then the files and `.git` are created. An error leaves the
   directory as it was.
2. Re-running in a project's own root says it `is already a project`
   (not `inside the project`).
3. The templates live in `luna.cmd.init.templates` (embedded Lua), the
   logic in `luna.cmd.init`; `src/cmd/init/init.c` only starts it.
4. The test child adds the entry's directory (`src/?.lua`,
   `src/lib/?.lua`) to `package.path` in a project, so
   `tests/greet_test.lua` can `require("greet")` as `luna run
   src/main.lua` does.
5. **Conflicts use `lstat` and files are created with `fs.open(path,
   "x")`**: a broken symbolic link with a template's name is a conflict,
   and a file that appears between the check and the write is never
   overwritten or written through.
