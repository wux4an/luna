---
title: Use libraries from others
order: 85
---

# Use libraries from others

A project can use a Lua library from a git repository. `luna add` names it once, `Luna.lock` pins it to exact bytes, and `luna run`, `luna test`, `luna build`, `luna lint` and `luna lsp` find its modules as if they were yours. Luna needs no git program: it fetches over HTTPS and compiles C with its own compiler. This guide shows how to add, update and remove a dependency.

## Add a dependency

Name a git repository the way Go does, with no scheme:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna writes the requirement in the `[dependencies]` table of `Luna.toml`, pins the exact files in `Luna.lock` (commit both), and keeps a copy of the modules in `.luna/deps/`, which the editor reads. Then `require("json")` works.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

A git requirement `v0.1.2` accepts newer compatible tags (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` pins a commit.

## Change a version

`luna add name@version` sets a requirement, `@commit` pins a commit and `@latest` upgrades. Nothing else moves unless you ask: a version in `Luna.lock` that still satisfies every requirement is kept.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Keep the files true to the code

`luna tidy` reads the modules your code requires. It adds the dependencies of `Luna.toml` that `Luna.lock` lacks, removes the ones nothing requires, fetches missing files and checks every pinned tree against its hash. `luna tidy --check` changes nothing and exits with 1 if anything would change, which suits CI.

```sh
luna tidy
luna tidy --check
```

A module that no dependency gives is error `E1202`, and luna never guesses where it comes from: name the source with `luna add`.

## C in a dependency

A dependency can bring C code through its `build.lua`. Luna runs that script in the build sandbox when your project builds, runs or tests, compiles the C with its own compiler for each target, and links the module only into programs that require it. What the script asks for (downloading with `build.fetch`, running a program) needs your permission, asked in the dependency's name; `--allow-run=<program>` or `-A` on `luna build`, `luna run` and `luna test` grants it. See [Run code before the build](build-script.md).

## Offline and safe

`--offline`, or `LUNA_OFFLINE=1`, never touches the network: a file that is not in luna's cache is error `E1207`. Downloads use HTTPS only, and a host that serves other bytes than the lock pins is error `E1203`, never an update.

The cache is private to its user: luna trusts the key `deps.key` and the trees in it, so they must belong to you (a key with group or other permissions, a link, or a directory that everybody can write is error `E1215`). A cache restored from a job you do not trust, and shared with your builds, is a decision to trust it.

## See also

- [Configure a project](config.md): the other settings of `Luna.toml`.
- [The luna command](../reference/cli.md): `luna add` and `luna tidy`.
- [Luna.toml](../reference/toml.md): the `[dependencies]` table.
