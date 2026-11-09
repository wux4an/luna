-- E06xx: projects (Luna.toml, `luna init`, finding files).
return {
  {
    code = "E0601",
    name = "toml-syntax",
    summary = "Luna.toml is not valid TOML",
    explain = [===[
`Luna.toml` must be TOML: `key = value` lines under `[table]` headers,
strings in quotes, arrays in brackets. The message gives the line.

```lua
-- [package]
-- name = hello
```

Quote strings:

```lua
-- [package]
-- name = "hello"
```
]===],
  },
  {
    code = "E0602",
    name = "unknown-key",
    summary = "a table or a key Luna.toml does not have",
    explain = [===[
`Luna.toml` is strict: `[package]` (`name`, `version`, `description`),
`[build]` (`entry`, `output`, `optimize`, `targets`), `[test]`
(`paths`, `timeout`, `jobs`), `[lint]`, `[fmt]`, `[doc]` and the tasks
under `[tasks]`, where each task has `desc`, `script`, `luna`, `depends`
and `env`. Anything else is an error, so a typo never goes unnoticed.

```lua
-- [build]
-- targe = ["linux/arm64"]
```

Use the key's name:

```lua
-- [build]
-- targets = ["linux/arm64"]
```
]===],
  },
  {
    code = "E0603",
    name = "invalid-value",
    summary = "a Luna.toml value of the wrong type or out of range",
    explain = [===[
Each key takes one kind of value: `optimize` is `speed`, `size` or
`debug`; `targets` and `paths` are arrays of strings; `timeout` and
`jobs` whole numbers of 0 or more.

```lua
-- [test]
-- timeout = "10s"
```

Give the value its kind:

```lua
-- [test]
-- timeout = 10
```
]===],
  },
  {
    code = "E0604",
    name = "invalid-name",
    summary = "a package name that is not `[a-z][a-z0-9_-]*`",
    explain = [===[
A package's name starts with a lowercase letter and holds lowercase
letters, digits, `_` and `-`, at most 64 characters: it names the
binary and, later, the package others depend on.

```lua
-- luna init "My App"
```

Choose a name that fits (`--name` when the directory's does not):

```lua
-- luna init "My App" --name my-app
```
]===],
  },
  {
    code = "E0605",
    name = "invalid-version",
    summary = "a version that is not MAJOR.MINOR.PATCH",
    explain = [===[
`version` is a semantic version: three numbers, and optionally a
pre-release or build part (`1.0.0-beta.1`, `1.0.0+build.5`).

```lua
-- version = "1.0"
```

Write all three numbers:

```lua
-- version = "1.0.0"
```
]===],
  },
  {
    code = "E0606",
    name = "path-outside",
    summary = "a Luna.toml path that leaves the project",
    explain = [===[
`entry`, `output` and the test `paths` are relative to the project's
root and stay inside it: no absolute paths, no `.` or `..` components.

```lua
-- [build]
-- output = "../dist"
```

Keep it inside the project:

```lua
-- [build]
-- output = "dist"
```
]===],
  },
  {
    code = "E0607",
    name = "no-project",
    summary = "no file was given and there is no Luna.toml here or above",
    explain = [===[
`luna run`, `luna build` and `luna test` without a file use the project:
the nearest `Luna.toml` from the current directory up. There is none.

```lua
-- cd /tmp && luna build
```

Pass a file, or create a project:

```lua
-- luna build app.lua
-- luna init hello && cd hello && luna build
```
]===],
  },
  {
    code = "E0608",
    name = "already-a-project",
    summary = "`luna init` where a project already is",
    explain = [===[
`luna init` never creates a project inside another: the directory has a
`Luna.toml`, or one of its parents has.

```lua
-- cd my-project/src && luna init tools
```

Create it elsewhere, or add the code to the existing project:

```lua
-- cd ~/code && luna init tools
```
]===],
  },
  {
    code = "E0609",
    name = "files-exist",
    summary = "`luna init` would overwrite files",
    explain = [===[
`luna init` never overwrites a file: some of the files it creates
(`Luna.toml`, `src/main.lua`, `README.md`…) already exist, and nothing
was written.

```lua
-- luna init .   (in a directory that has a README.md)
```

Move or rename them, or create the project in a new directory:

```lua
-- luna init hello
```
]===],
  },
  {
    code = "E0610",
    name = "not-a-directory",
    summary = "`luna init` given a file where a directory belongs",
    explain = [===[
`luna init <dir>` creates the project in `<dir>`: that path is a file.

```lua
-- luna init notes.txt
```

Name a directory (it is created when missing):

```lua
-- luna init notes
```
]===],
  },
  {
    code = "E0611",
    name = "path-not-found",
    summary = "a path given to luna does not exist",
    explain = [===[
A file or a directory named on the command line (`luna test <path>`) is
not there.

```lua
-- luna test test/
```

Check the path (tests usually live in `tests/`):

```lua
-- luna test tests/
```
]===],
  },
  {
    code = "E0612",
    name = "lint-needs-project",
    summary = "luna lint without paths, outside a project",
    explain = [===[
`luna lint` with no paths checks the project, which is found by its
`Luna.toml` here or in a directory above. Outside a project it works
only on the files and directories named.

```lua
-- luna lint   (in a directory with no Luna.toml above it)
```

Name what to check, or create a project with `luna init`:

```lua
-- luna lint src/ main.lua
```
]===],
  },
}
