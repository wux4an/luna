-- E12xx: dependencies (internals/specs/dependencies.md).
return {
  {
    code = "E1201",
    name = "bad-dependency-name",
    summary = "a name that is not <host>/<path>, the path of a git repository",
    explain = [===[
A dependency is named by the path of its git repository, without a scheme
(`github.com/rxi/json.lua`). Anything else is refused: a bare name such as
`inspect` names no repository, and luna never guesses a source.

```lua
-- Luna.toml
-- [dependencies]
-- "inspect" = "~> 3.1"
```

Name the repository: `luna add github.com/kikito/inspect.lua`.
]===],
  },
  {
    code = "E1202",
    name = "missing-dependency",
    summary = "a required module that no dependency gives",
    explain = [===[
The code requires a module that the project, `@std` and the locked
dependencies do not give. `luna tidy` never guesses where a module comes
from: name the source with `luna add`.

```lua
-- src/main.lua
local inspect = require("inspect")   -- no project file, no dependency
```

Add the dependency that gives it (`luna add github.com/kikito/inspect.lua`),
or write the module in the project.
]===],
  },
  {
    code = "E1203",
    name = "dependency-lock",
    summary = "Luna.lock cannot be read, or a tree does not match its hash",
    explain = [===[
`Luna.lock` pins every dependency to the hash of its files (`tree = "h1:..."`).
This error says that the lock does not parse, has a version luna does
not know, or that the files of a package are not the ones pinned: the
host served other bytes for a tag or a commit, or a tree in luna's cache
was changed. luna never rewrites the lock to hide it.

```lua
-- Luna.lock
-- version = 7
```

If you trust the new content, delete the package's table from `Luna.lock`
and run `luna tidy`; otherwise keep the lock and find out who changed the
source.
]===],
  },
  {
    code = "E1204",
    name = "dependency-conflict",
    summary = "no version satisfies every requirement",
    explain = [===[
A package appears once in a program, so one version must satisfy every
requirement on it: the project's and those of the other dependencies.
The message lists each requirement and who made it.

```lua
-- Luna.toml
-- [dependencies]
-- "github.com/kikito/inspect.lua" = "v3.1.0"   -- while another package wants v2.0.0
```

Relax a requirement in `Luna.toml`, or add the version the others accept
(`luna add github.com/kikito/inspect.lua@v2.0.0`).
]===],
  },
  {
    code = "E1205",
    name = "module-clash",
    summary = "a module name given twice",
    explain = [===[
Two packages give the same module name, or a package gives a name that the
project or `@std` already has. Lua keeps one module per name, so luna
refuses to pick one silently. The message names both owners.

The same goes for what a dependency's `build.lua` generates: its modules must
be below a name the package owns (its own modules, or its short name:
`json.version` for a package that gives `json`), and may not be a name of
`@std`, `luna` or Lua, one the project has, or one another package or script
has. A script cannot take over a module of the project this way. The files
the scripts generate (`build.file`) share one directory, so a path that two
scripts make (two dependencies', or one and the project's own) is refused too.

```lua
-- two dependencies that both contain json.lua: require("json") is ambiguous
```

Remove one of the dependencies, or rename the module in the project.
]===],
  },
  {
    code = "E1206",
    name = "dependencies-not-editable",
    summary = "[dependencies] in a form luna cannot edit",
    explain = [===[
luna rewrites only the text of the `[dependencies]` table. A table written
inline (`dependencies = { ... }`) or with dotted keys cannot be edited without
losing what you wrote, so luna stops.

```lua
-- Luna.toml
-- [package]
-- dependencies = { "github.com/rxi/json.lua" = "v0.1.2" }
```

Write the table as `[dependencies]`, with one `"name" = "requirement"` per line.
]===],
  },
  {
    code = "E1207",
    name = "dependency-offline",
    summary = "a tree that must be fetched while offline",
    explain = [===[
`--offline` (or `LUNA_OFFLINE=1`) forbids the network, and a locked tree is not
in luna's cache.

```lua
-- LUNA_OFFLINE=1 luna run
```

Run the command once online, or without `--offline`, to fill the cache.
]===],
  },
  {
    code = "E1208",
    name = "git-host-unsupported",
    summary = "a git host luna cannot fetch from",
    explain = [===[
luna fetches a repository's tree as the host's archive of a commit, and knows
that of GitHub, GitLab, Codeberg and other Forgejo or Gitea hosts and
sourcehut. A host with no such archive is not supported yet.

```lua
-- Luna.toml
-- [dependencies]
-- "git.example.org/me/lib" = "v1.0.0"
```

Use a mirror on a supported host.
]===],
  },
  {
    code = "E1209",
    name = "dependency-network",
    summary = "a network or HTTP failure",
    explain = [===[
A download failed: the connection, a status that is not 200, a redirect to a
host that is not HTTPS, or an answer larger than the limit. The message has
the URL and what happened.

```lua
-- https://github.com/rxi/json.lua/info/refs: 502
```

Try again; behind a proxy, check `HTTPS_PROXY`.
]===],
  },
  {
    code = "E1210",
    name = "dependency-version-missing",
    summary = "a version, tag or commit that does not exist",
    explain = [===[
The source has no such version of the package, or no tag that satisfies the
requirement.

```lua
-- luna add github.com/rxi/json.lua@v9.9.9
```

List what exists on the host (the tags of the repository) and name one of
them.
]===],
  },
  {
    code = "E1211",
    name = "dependencies-mirror-link",
    summary = "the project's .luna/deps is, or is under, a link",
    explain = [===[
`luna add`, `luna tidy` and the commands that run a program make `.luna/deps/`
match `Luna.lock`: they write the modules of the dependencies there and remove
what the lock no longer has. They never do it through a link, because a link
could lead out of the project and luna would write, or empty, what is there.

```lua
-- shell: ln -s /somewhere/else .luna/deps
```

Remove the link (`rm .luna/deps`) and run the command again: it makes the
directory itself.
]===],
  },
  {
    code = "E1212",
    name = "dependencies-busy",
    summary = "another luna is changing this project's dependencies",
    explain = [===[
`luna add`, `luna tidy` and the fetch that `luna run`, `test` and `build` do
read `Luna.toml`, `Luna.lock` and `.luna/deps/` and write them back, so only
one of them works on a project at a time (`.luna/lock` holds the process that
does). This one waited 30 seconds for it. A lock whose process is gone is
taken over by itself.

```lua
-- two shells: luna add github.com/a/b  and  luna add github.com/c/d
```

Wait for the other command, or end it, and run this one again.
]===],
  },
  {
    code = "E1213",
    name = "dependencies-too-many",
    summary = "the dependencies need too many packages",
    explain = [===[
Resolving the requirements reached more than 1000 packages, which no real
project needs; luna stops instead of fetching on without end (a package may
name others that name others).

```lua
-- Luna.toml: a dependency whose own requirements fan out forever
```

Remove the dependency that brings them in, or ask its author to cut theirs.
]===],
  },
  {
    code = "E1214",
    name = "dependencies-test-hosts",
    summary = "LUNA_DEPS_TEST_HOSTS has an entry that is not a loopback http base",
    explain = [===[
`LUNA_DEPS_TEST_HOSTS` points luna's downloads at test servers:
`host=base,host=base`, where each base is an `http://` address of this machine
(`127.0.0.1`, `localhost` or `[::1]`, with no user name or password). An entry
that is anything else is refused before a request is made: ignoring it would
send luna to the real host.

```lua
-- shell: LUNA_DEPS_TEST_HOSTS=github.com=https://example.org luna add github.com/a/b
```

Write the entry as `github.com=http://127.0.0.1:4000`, or unset the variable.
]===],
  },
  {
    code = "E1215",
    name = "dependencies-cache-untrusted",
    summary = "the cache is not private to its user",
    explain = [===[
The cache is what luna trusts to tell a mirror it wrote (`.luna/deps/`) from one that came with a
repository: its key `deps.key` seals every mirror, and its trees are what the mirrors are made from. Luna
uses them only when they are this user's own: the key must be a regular file (never a link) owned by you with
no group or other permissions, and the cache directories must be yours and not writable by everybody.
Anything else, such as a shared CI cache restored from a job you do not trust, is refused.

```lua
-- shell: chmod 644 ~/.cache/luna/deps.key
```

Fix the owner and mode (`chmod 600` for the key, `chmod 755` for the directories), remove the cache
so luna makes it again, or set `LUNA_CACHE_DIR` to a directory of your own.
]===],
  },
  {
    code = "W1201",
    name = "tidy-dynamic-require",
    summary = "luna tidy kept dependencies: the code requires by a name it cannot read",
    explain = [===[
`luna tidy` removes a dependency that nothing requires. It finds what the code
requires on its compiled form, by literal names (`require("json")`, and
`pcall(require, "json")` for an optional one). A `require(name)`, a
`local r = require` or an `xpcall(require, …)` can load any module, so
while the code has one, tidy removes nothing: it lists the dependencies it
would have removed as kept, and the places.

```lua
local name = "json"
local json = require(name)
```

Require by a literal name where you can, or remove the dependency yourself
(`Luna.toml`, then `luna tidy`).
]===],
  },
}
