# Spec: dependencies (`luna add`, `luna tidy`, `Luna.lock`)

Status: **approved** (2026-11-10). Plan and tasks: `tasks/dependencies/`. Roadmap: items 4.3 and 4.4 of `tasks/roadmap.md`.

## Objective

A project uses code written by others: a Lua library from a git
repository. `luna add` names it once, `Luna.lock`
pins it to exact bytes, and from then on `luna run`, `test`, `build`,
`lint`, `lsp` and `doc` find its modules as if they were the project's.
`luna tidy` keeps `Luna.toml` and `Luna.lock` true to the code: it adds what
the code requires and the lock lacks, removes what nothing requires, and
checks every pinned tree.

luna needs nothing from the host: no git program. It fetches over
HTTPS (@std.http.client), unpacks with @std.archive, hashes with @std.hash,
and compiles C with its own compiler, for every target. Fetching a
dependency never runs a program: a dependency's `build.lua` runs only when
the project builds, runs or tests, in the build sandbox.

Who: anyone writing a luna project; agents (`luna add` and `luna tidy` are
the whole interface, and their errors say what to type).

The prototype had a `[dependencies]` table and a JSON lock, and its `Tidy()`
was `return nil`: nothing of its behaviour is kept.

## The source

Dependencies are git repositories, named Go style and fetched by luna
itself.

## `Luna.toml`

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"              # a tag: at least this version
"codeberg.org/ana/strings" = { commit = "4f1c0de2" }
"github.com/kikito/inspect.lua" = "v3.1.3"
```

- Keys are dependency names (above). A value is a version requirement
  string, or a table with exactly one of `version` (the same string) and
  `commit` (at least 7 hex digits).
- A requirement `v1.2.0` means `>= 1.2.0, < 2.0.0` (`0.x`: `< 0.(x+1)`),
  Cargo's caret.
- The schema is strict, as the rest of `Luna.toml`: a bad name, value or key
  is E0603/E0606 at `dependencies.<name>`, on every load.
- A library project says where its modules are with `[package] modules`
  (default `"src"`).

## `Luna.lock`

TOML, written only by luna, sorted, one table per package of the whole
graph (direct and indirect), stable bytes for the same graph:

```toml
# Written by luna (luna add, luna tidy). Do not edit.
version = 1

[[package]]
name = "github.com/rxi/json.lua"
version = "v0.1.2"
commit = "dbf4b2dd2eb7c23be2773c89eb059dadd6436f94"
tree = "h1:3m9TQ0r9…="
modules = ["json"]
requires = []

[[package]]
name = "github.com/kikito/inspect.lua"
version = "v3.1.3"
commit = "2c0d6d1f0a7b…"
tree = "h1:…"
modules = ["inspect"]
requires = []
```

- Committed with the project. A lock that does not parse, has an unknown
  `version`, or disagrees with a tree it pins is an error (E1203), never
  rewritten silently.

## Resolution

One version of each package for the whole graph (two in one program would
clash in `package.loaded`):

- A version already in the lock that satisfies every requirement on it is
  kept: nothing moves unless asked (`luna add <name>@<version>`,
  `@latest`).
- Else the highest version that satisfies all of them (semver tags,
  pre-releases only when a requirement names one).
- None: E1204 with the requirements and who made each
  (`github.com/a/x wants ^3.1.0; github.com/b/y wants ^2.0.0`).
- Two packages giving the same module name, or one giving a name of the
  project's own modules or of `@std`/`std.`: E1205, naming both.

## Where modules come from

- A pinned tree lives once in luna's cache, `<cache>/deps/<tree hash>/`,
  read-only, shared by every project; it is checked against its hash when
  written, and luna writes it only through a temporary and a rename.
- `luna run`, `luna test` and `luna build` look up a `require` in the
  project, then in the locked dependencies' modules (by name, from the
  lock: no search through directories), then `@std`. A locked tree missing
  from the cache is fetched first (hash-checked, the lock unchanged); with
  `--offline` or `LUNA_OFFLINE=1` that is E1207. A project without
  `Luna.lock` behaves as today.
- The project's `.luna/deps/` (gitignored, as `.luna/build/` of build.lua
  is) is what the editor and the tools read: one directory per locked
  package with its modules laid out by their `require` names (Lua files
  copied),
  and `path`, the dependencies' search entries for `luna run`'s fast path.
  `luna add`, `tidy` and any fetch rewrite it to match the lock (only what
  differs, removing what the lock no longer has); a missing or stale
  `.luna/deps/` is remade from the cache, never trusted over the lock.
- `luna lint`, `luna lsp` and `luna doc` give LuaLS `.luna/deps/` as a
  library: no unknown-module warnings, types and hovers from the
  dependencies' annotations, and a dependency's own lints are never
  reported.
- C modules of a dependency are its `build.lua`'s `build.native` modules,
  merged with the project's (decision 20): a host debug program for
  `luna run`/`luna test` of a file that requires one, per target for
  `luna build`.
- A dependency's `build.lua` runs before its dependent's, in the same
  sandbox, with prompts that name the dependency; the root project's
  `[build] allow` does not grant anything to a dependency (only flags and
  prompts do).

## Command line

```
luna add <name>[@<version>|@<commit>|@latest]…   add or change dependencies, then tidy
luna tidy [--check]                                Luna.toml and Luna.lock true to the code
```

Both need a project (E0607 outside one, at once).

### `luna add`

- `luna add github.com/rxi/json.lua` takes the highest tag (or the default
  branch's commit when there is no semver tag, with a note), writes
  `"github.com/rxi/json.lua" = "v0.1.2"` (the caret requirement of what it
  chose), resolves, fetches and writes the lock.
- `@latest` upgrades a dependency already there; `@<version>` sets it.
- A bare name without `/` (`luna add inspect`) is E1201, with any git
  dependency already locked that gives a module of that name as a
  suggestion.
- It prints what changed: `+ github.com/kikito/inspect.lua v3.1.3 (inspect)`,
  `~ … v0.1.1 → v0.1.2`.

### `luna tidy`

1. Reads every Lua file of the project the way `luna build` does (require
   calls on the bytecode, literal names; the sources of `[test]`, the
   entry, `build.lua` and `[tasks]` scripts included; fixtures that are
   other projects excluded, as `luna test` excludes them).
2. A required name the project and `@std` do not give and no locked
   package gives: if a direct dependency in `Luna.toml` is not locked yet,
   it is resolved now; otherwise E1202 with the module name, the files
   that require it and how to name a source (`luna add <host>/<path>`).
   tidy never guesses a source.
3. A direct dependency none of whose modules is required by the project:
   removed from `[dependencies]` (Go's tidy). Indirect packages nothing
   reaches any more: removed from the lock.
4. Missing trees are fetched; every pinned tree is checked against its
   hash (E1203 on a mismatch, which names the package and both hashes).
5. `Luna.lock` and `[dependencies]` are written only if they change, each
   to a temporary and renamed.

`--check` does 1–4 without writing (and fetches nothing new) and exits 1
with the list of what would change: for CI and `luna task check`.

### Editing `Luna.toml`

luna rewrites only the `[dependencies]` table's text: everything outside it
is kept byte for byte, entries are sorted by name, one per line, and a
comment on an entry's line stays with the entry. A `Luna.toml` without the
table gets it at its end. Inline `dependencies = {…}` in `[package]` or a
dotted key form is E1206 (luna cannot edit it without losing what you
wrote).

## Errors (registry, E12xx)

| Code | Meaning |
|---|---|
| E1201 | a name that is not `<host>/<path>`, the path of a git repository |
| E1202 | a required module no dependency gives |
| E1203 | `Luna.lock` unreadable, or a tree that does not match its hash |
| E1204 | no version satisfies every requirement |
| E1205 | a module name given twice (two packages, or a package and the project/@std) |
| E1206 | `[dependencies]` in a form luna cannot edit |
| E1207 | a tree that must be fetched while offline |
| E1208 | a git host luna cannot fetch from (this version) |
| E1209 | a network or HTTP failure (the URL and the status) |
| E1210 | a version, tag or commit that does not exist |
| E1211 | `.luna/deps` that is a link, or under one |
| E1212 | another luna is changing the project's dependencies (waited 30 s) |
| E1213 | a resolution that reaches more than 1000 packages |
| E1214 | an invalid `LUNA_DEPS_TEST_HOSTS` entry |
| E1215 | the cache is not private to its user (its key, or its directories: a link, another owner, others can write) |
| W1201 | `luna tidy` kept dependencies: the code requires by a name it cannot read |

## Security

- Downloads are HTTPS only; redirects stay on HTTPS. Archives are
  extracted by @std.archive (no `..`, no absolute paths, no links out) into
  a temporary under the cache, hashed, then renamed into place.
- Fetching never executes anything: `Luna.toml`s are parsed, nothing else of a
  dependency is read. Code of a dependency
  runs only when the project runs it, and its `build.lua` only in the
  sandbox, with permissions asked in its name.
- The lock pins trees: a host that changes a tag, or serves other bytes for
  a commit, is E1203, not an update.
- Limits on what is downloaded (archive size, file count),
  as @std.archive and @std.http.client already have.

## Project structure

```
src/cmd/add/add.lua         the cli.command: names → requirements → deps pipeline
src/cmd/tidy/tidy.lua       the cli.command: scan → resolve → fetch → write
src/cmd/deps/               what add, tidy and the other commands share:
  names.lua                 parse names and requirements
  semver.lua                git versions (@std.semver)
  resolve.lua               the one-version-per-package resolution (pure)
  lock.lua                  read, write, check Luna.lock
  manifest.lua              Luna.toml's [dependencies]: read, rewrite in place
  git.lua                   smart HTTP refs, forge archives
  fetch.lua                 the cache: download, extract, hash, rename
  tree.lua                  h1: tree hashes
  modules.lua               a package's module names → files
  scan.lua                  the project's requires (shared with luna build's resolve)
src/cmd/build/resolve.lua   finds modules of locked packages
src/runtime/                package search for luna run (dependencies' modules)
src/cmd/deps/project.lua    the project's .luna/deps/ (editor and run's fast path)
src/cmd/deps/guard.lua      one luna at a time changes a project's dependencies (.luna/lock)
src/cmd/lib/luals.lua       .luna/deps/ as a LuaLS library
tests/deps/                 unit tests (pure parts) and end to end over a local HTTPS server
```

## Testing strategy

- Never the internet: an @std.http server in the tests plays a git host
  (smart HTTP refs, archives); luna is pointed at it with a test-only
  variable (`LUNA_DEPS_TEST_HOSTS`, a host → `http://127.0.0.1:port` map,
  read only by a luna built for tests: decided in the plan).
- Unit: names, requirements, version order, resolution (keep the lock, highest,
  conflicts with their path, one module name twice), tree hashes (Go's
  dirhash vectors), the `[dependencies]` rewrite (text outside untouched,
  comments kept), lock round trip.
- End to end, empty environment: `luna add` of git libraries;
  `luna run`/`test`/`build` using them; a dependency whose `build.lua` makes
  a C module in a built binary for amd64 (arm64/rv64 build too); tidy
  removing an unused dependency, finding a missing one, `--check`;
  a changed tree is E1203; offline; a name that is not a git path is E1201;
  `.luna/deps/` following the lock.
- luna's catalogs: every message in six languages.

## Boundaries

- Always: HTTPS only; trees pinned by hash; a dependency's `build.lua` only
  in the sandbox, with permissions asked in its name;
  the lock written only by luna; `Luna.toml` outside `[dependencies]`
  untouched.
- Ask first: another source (a registry of our own, a git pack fetch),
  vendoring into the project, a `luna deps` tree command, more than one
  version of a package.
- Never: run git; run a host program on fetching a dependency; guess where a module comes
  from; change a lock during `run`/`test`/`build`.

## Success criteria

- `luna add github.com/rxi/json.lua` in a fresh `luna init` project, then
  `require("json")` in `src/main.lua`: `luna run`, `luna test`, `luna build`
  and `luna lint` all work, and the binary has the module.
- A second library and a dependency whose `build.lua` makes a C module
  work the same; the C module is linked into a static binary.
- Removing the `require` and running `luna tidy` removes the dependency
  from both files; `luna tidy --check` fails before and passes after.
- The same `Luna.toml` and `Luna.lock` give the same binary bytes on another
  machine with an empty cache.

## Decisions

1. Sources (2026-11-10, the user): git, Go style, fetched by luna without
   git.
2. `add` and `tidy` are one spec (2026-11-10, the user).
3. The lock pins trees (Go's `h1:` dirhash), not archive bytes: hosts
   recompress archives.
4. One version per package in a graph (Lua has one `package.loaded`);
   Cargo's rule for which one (keep the locked one, else the highest).
5. git requirements are carets (`v1.2.0` = `>= 1.2.0, < 2`).
6. `run`/`test`/`build` fetch a locked tree that is missing (Cargo), never
   change the lock; `--offline`/`LUNA_OFFLINE`.
7. `tidy` removes unused direct dependencies (Go) and never adds one it
   cannot name: `luna add` is how a new source enters.
8. Hosts without a known archive URL: later, by fetching a pack over git's
   smart HTTP (pack parsing with deltas) when a real project needs it.
9. What the editor needs lives in the project's `.luna/deps/` (2026-11-10,
    the user), as build.lua's modules live in `.luna/build/`.
10. Pointing luna at test servers (2026-11-10, slices D1 and D4): `LUNA_DEPS_TEST_HOSTS`
    (`host=base,…`) makes luna reach a named host at `base` instead (the
    request is rewritten after the HTTPS check, redirects included), and only
    a loopback `http://` base (`127.0.0.1`, `localhost`, `[::1]`) is honoured:
    any other value is E1214 (D32), so the variable can never send a request off
    the machine, and no special build of luna is needed. Unit tests give the
    same map and a cache directory with `fetch.inject`.
11. `requires` in `Luna.lock` (2026-11-10): each entry is `"<name> <requirement>"`
    (`"github.com/a/b v1.2.0"`,
    `"github.com/a/b commit 4f1c0de2"`), so a locked package is kept without
    the network and its requirements still count when another requirement
    arrives. A git package with no tag has the first 12 digits of its commit
    as `version`.
12. `luna add` details (2026-11-10): a name already in `[dependencies]` with no
    `@…` is a no-op with a note (`@latest` upgrades). `@<version>` writes that
    version as the requirement and unlocks the package, so the highest
    version that satisfies it is chosen, as `cargo add foo@1.2.0` does.
    `@<commit>` writes the commit as typed (7 to 40 digits); a short one is
    found only among the commits that a tag or branch points at (the host's
    archive of a full 40-digit hash always works). Without `@…`, a git
    repository gets its highest stable tag, or its default branch's commit
    with a note. `add` writes Luna.toml, Luna.lock and `.luna/deps/` and does
    not prune (`luna tidy` does).
13. Resolution (2026-11-10): a requirement nothing satisfies is E1210 when one
    requirement asked (with what exists) and E1204 when several did.
14. Symlinks and special files in a downloaded archive are skipped (never
    extracted, not part of the tree hash) rather than refused: real repositories
    carry them, and none can escape (the archive extraction is the safe one of
    @std.archive).
15. Modules of a git tree (2026-11-10): a
    Luna.toml's `[package] modules`, else its `src`, `lua` or `lib` directory,
    else its root without the directories that are not modules (`test`,
    `tests`, `spec`, `bench`, `examples`, `docs`, `scripts`, `vendor`,
    `build`, `dist`) and hidden ones.
16. `.luna/deps/` (2026-11-10): each package's modules are laid out by name
    (`x.y` is `x/y.lua`; a module whose file is `init.lua` is `x/y/init.lua`),
    `path` has `?.lua` and `?/init.lua` for each package (root-relative lines),
    `stamp` vouches for the mirror (D34; it was the sha256 of the lock). `luna_runtime_use_root` (C)
    appends the lines of `path` to `package.path`, so `luna run`, the test
    children, threads and the build's search all see the same templates. A
    chunkname is root-relative (`@.luna/deps/<package>/<module>.lua`): the same
    in `run`, `test` and a binary.
17. The fast path (2026-11-10; refined by D34): `luna run <file>` goes through the command line
    (about 45 ms more) only when the file's project has a `Luna.lock` whose mirror is not the one luna
    wrote for it (a tree may have to be fetched, the mirror made); a project without a lock, and one whose `.luna/deps` is valid, keep the C fast path. `luna run`, `test` and `build` take `--offline`; `LUNA_OFFLINE` does the
    same everywhere.
18. `-A` and `--allow-*` are flags of `luna build`, `run` and `test` only, for
    a dependency's `build.lua` (slice D10); `luna add` and `luna tidy` never run
    one and have none.
19. Names that the lock holds are validated when it is read (2026-11-10):
    module names and versions must be URL-safe. A key the lock does not know is E1203
    (C modules come from a dependency's `build.lua`, never from the lock).
20. A dependency's `build.lua` results (modules, natives, files) are merged
    into the project's results (2026-11-10), so `luna run <file>` still runs
    no script. Its files share one directory with the project's; a path two scripts make is E1205 (D33).
21. E1211 (2026-11-10): `.luna/deps` that is a link, or under one, is refused
    before anything is written (else the mirror would write through it).
22. Diagnostics of code under `.luna/deps/` are never reported, in `luna
    lint`, `lsp`, `doc` and `luna build`'s lint and resolve warnings.
23. Text that came from a dependency is never printed raw (2026-11-10, review H3, L1): labels,
    module and file names, what a failed build printed.
    `luna.cmd.build.permissions` has the one sanitizer: `line` (one line), `text` (newlines and tabs
    kept) and `show` (`line` with quotes escaped), all writing C0 controls, DEL, the C1 controls in
    UTF-8, the bidi marks (U+061C, U+200E/F, U+202A-E, U+2066-9) and bytes that are not UTF-8 as
    `\xNN`. The prompt and the refusals of `permissions.new` pass everything through it, `ui.fail`,
    `ui.warn` and `ui.error` do so for every message they print (a safety net: a message may carry
    anything), and `luna add` does so for its notes.
24. The mirror (2026-11-10, review M2, M4, L4): a package's directory in `.luna/deps/` is one path
    component, its canonical name with every character but letters, digits, `.`, `_`, `~` and `-`
    written `%XX` (`github.com%2Fa%2Fb`; `%` itself is escaped): injective and
    prefix-free, so `github.com/a/b`'s module `c.x` and `github.com/a/b/c`'s module `x` cannot meet. A
    sync makes each package's directory whole in a fresh `.new<pid>-<dir>` and renames it over the old
    one, and removes every other entry of `.luna/deps/` (a link is removed, never followed), so no
    write goes through what the project left there; a package directory that is itself a link is
    E1211. `.luna/deps/path` is a source of modules only beside a `Luna.lock` (C: the file must exist)
    and, for luna's own readers (`project.templates`, so `luna build`), while `stamp` is the lock's
    hash: a mirror that came without a lock vouches for nothing.
25. What a dependency's `build.lua` generates (2026-11-10, review H1; refines D20): every module and
    native module is checked each time the scripts are merged (a cache hit included), and a name that
    breaks a rule is E1205 naming the package: it must not be `std`, `std.*`, `@std…`, `luna`, `luna.*`
    or the first component of a Lua library (`string`…), nor a module the project's files give, its own
    `build.lua` generated, any locked package gives or an
    earlier script generated; and it must be below a name the package owns: its first component is
    the first component of one of its lock `modules` names, or its short name (the last
    component of `github.com/ana/gen` is `gen`, `.` and other characters
    written `_`). So `gen`'s script generates `gen.version`, never `config`. `resolve.clashes` also
    refuses `luna` and `luna.*` as a package's own module. Files of two scripts that share a path are
    E1205 (D33).
26. Names that `Luna.lock` accepts (2026-11-10, review M1, L2): `lock.write` and `apply.plan` decode what
    they would write and refuse (E1203, before any file is changed) what `lock.decode` would reject,
    so a package can never make a project unreadable. A file whose name is not a module name
    (`we ird.lua`) is skipped by the autodetection of a tree's modules; a dependency of a package that
    `names.parse` refuses is E1201 naming the package.
27. What `luna tidy` reads (2026-11-10, review M3): `pcall(require, "x")` is an optional require (the
    compiler's `dynamic` list carries `optional = "x"`): it keeps a dependency that gives `x`, and
    is never a missing module. Any other use that names no literal (`require(name)`, `local r =
    require`, `xpcall(require, …)`) is a dynamic use: while the project has one, tidy removes nothing
    and says so (W1201, with the places and what it kept). `luna build` is as before: dynamic uses are
    warnings there.
28. One luna at a time (2026-11-10, review M5; the file and its rules are D36's since the second review): `luna add`, `luna tidy` (not `--check`) and the fetch of
    `run`, `test` and `build` take `<root>/.luna/lock`, a file made with O_EXCL that holds the pid of
    its owner, around reading Luna.toml and Luna.lock, deciding and writing Luna.toml, Luna.lock and
    `.luna/deps/`. A lock whose pid is gone (`/proc/<pid>`) is taken over (moved aside by a rename:
    one winner), a live one is waited for 30 s (E1212). The lock is reentrant in one process, the
    project is read again once it is held, and `.luna` that is a link is E1211.
29. `[dependencies]` edits are read back (2026-11-10, review M6): the table's header is found by its
    parsed key path (`["dependencies"]`, `[ 'dependencies' ]` are the table), keys are read with
    their escapes, and the text that results is decoded with the TOML decoder: the tables outside
    `[dependencies]` must be the same and the dependencies must be the old ones with the changes, or
    the answer is E1206 and the file is untouched (a `[dependencies]` line inside a multi-line string
    is found that way). An entry not touched keeps its line as written, a touched one is written with its
    name. The file's line ends stay (each line keeps its own;
    new lines take the table header's) and a text that is not TOML is E1206.
30. Test hosts, again (2026-11-10, review L3): a base in `LUNA_DEPS_TEST_HOSTS` is parsed with
    @std.url and honoured only as `http://` with no user name or password and a host that is
    `localhost` or a loopback address (@std.net), not matched as text.
31. Hardening (2026-11-10): a requirement written on the command line (`@…`) with a control
    character, quote or backslash is E1201 and `req.parse` refuses them; a resolution stops at 1000
    packages (E1213); the temporary directory of a download is removed on every failure (`fetch.discard`
    opens up each directory an archive left unreadable before listing it, never following links).
32. Invalid test hosts are an error (2026-11-10): an entry of `LUNA_DEPS_TEST_HOSTS` (or of
    `fetch.inject`) that is not `host=<loopback http base>`, or has no `=`, is E1214 before the request
    is made, shown sanitized; ignoring it would have sent luna to the real host. Empty entries
    (`,,`) are skipped.
33. File clashes (2026-11-10; refines D20, D25): the files that the scripts generate (`build.file`) share
    one directory in a program, so `scripts.merge` checks, before copying anything, that no path is made
    by two scripts (dependencies', in their order, then the project's own): a clash is E1205 naming both
    owners (`the project's build.lua` for the root), whatever the contents. Files of one script never clash
    with themselves. Distinct paths merge as before.
34. The mirror is only trusted when luna wrote it (2026-11-10): the stamp was the sha256 of the lock, which
    anyone can compute, so a repository that committed a `.luna/deps` (a stamp, a `path` and modules)
    could make `luna run` execute its files. Now `.luna/deps/stamp` is
    ```
    luna deps 3 / lock <sha256 of Luna.lock's bytes>
    d|f <size> <mtime ns> <ctime ns> <path>   one line per directory and file of each package, and `path`
    mac <HMAC-SHA256 of everything above>
    ```
    keyed with `<cache>/deps.key` (32 random bytes in hex, 0600, made by luna when it first seals a mirror,
    `getrandom`): a key that never leaves the machine, so a stamp that arrives with a repository, or was
    made with another cache, fails the MAC and the mirror is made again from the cache (luna add, tidy and the
    fetch of run, test and build do it). The entries bind the content: a file edited, added or removed in
    a package's directory changes its size or its times (the ctime cannot be set by a program), so the
    check is one `lstat` per entry, no hashing and no directory walk, the same C function
    (`luna_mirror_valid`, `src/core/compiler.c`; Lua sees it as `luna.internal.mirror_valid`/`mirror_seal`) for
    `luna run <file>`'s fast path and for `project.ensure`/`templates`. A change in the same few
    milliseconds as the sealing (the kernel's clock tick) is not seen: an attacker that can write there at
    that moment already runs code as the user. The lock is hashed as written
    (a reformatted lock remakes the mirror once). `luna lint`, `doc` and `lsp` give LuaLS the mirror as a
    library whatever its stamp (they run none of it).
35. Fewer downloads and a faster `luna add` (2026-11-10): a download that made a tree is remembered by its
    URL in `<cache>/deps/index/<sha256 of the key>` (the hash of the
    tree), so the same archive is not downloaded again while its tree is in the cache; one command shares one
    source (a repository's refs are asked once per `add` or `tidy`); `luna tidy` hashes each cached tree once
    per run and never a tree it wrote itself (`fetch.verify`'s `memo`); and `luna add` with several new or
    moving dependencies fetches their refs and the archives of the versions each would choose
    side by side with @std.async (`sources.warm`; only the network and the cache are touched, so nothing is
    asked of the user, and a failure is left for the resolver to report; a version another requirement turns
    down is downloaded for nothing). Not done, by measurement: scanning a project's requires is dominated by compiling each file,
    which costs as much as hashing it, so no cache by content.
36. The guard is a flock (2026-11-10, second review M3; replaces D28's file made with O_EXCL and a pid): the
    project's `.luna/lock` is a file the project controls, so luna trusted a pid it could not judge (an empty
    file, an unparsable one or a live foreign pid blocked `run`, `test` and `build` for 30 s and then E1212,
    forever; a link to `/dev/zero` was read whole). Now `luna.internal.lock_try(path, pid)` (C,
    `src/core/compiler.c`) takes `flock(LOCK_EX | LOCK_NB)` on it: the kernel drops the lock when the process
    ends however it ends, so there is no stale lock and nothing to take over, and a file's content decides
    nothing (it holds the owner's pid only to name it in E1212, read as 64 bytes at most). Before opening, an
    `lstat`: what is not a regular file is removed (a directory is moved aside); the open uses
    `O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC` (a FIFO or a device never hangs it), `fstat` must say regular file,
    and the path must still name the inode that is held. A holder never unlinks the file (a waiter would hold an
    unlinked inode while another created a new one: two owners). The lock stays reentrant in a process and waits
    30 s (E1212). `luna run` does not take it when the mirror is valid (`project.ensure` checks first), so
    the no-change path never touches the file.
37. Only a mirror luna sealed is a source of modules, in every caller (2026-11-10, second review M2):
    `luna_runtime_use_root` itself calls `luna_mirror_valid` before it reads `.luna/deps/path`, so the test
    children, doc tests, threads, `run --watch` and any later caller are covered; a program without luna's
    frontend (a binary) has no check (a weak reference) and no templates. `luna test` ensures the mirror of
    every test file's project, not only the cwd's, before the children start, so a valid project's dependencies
    still work for a file given from another directory.
38. The editor's reader never follows a link (2026-11-10, second review L1): `project.templates(root, true)`
    (lint, lsp, doc) `lstat`s `.luna`, `.luna/deps` and `path`, requires every package directory it uses to be a
    real directory with only real files and directories inside (a link anywhere skips the package), caps `path`
    at 1 MiB, and refuses a `..` component or a directory named `.` or `..`. A package that is not there
    gives no template.
39. The cache is private to its user (2026-11-10, second review L2): it is the trust root of D34. `deps.key` is
    read with `O_NOFOLLOW` and refused (E1215) unless it is a regular file owned by the effective user with no
    group or other bits, and the cache directory must be a directory of that user that others cannot write (a
    group-writable one is allowed: a user's own group is common, and whoever replaces an entry owns the new
    one, which the owner checks refuse). `fetch.have` accepts a tree directory only when it is a real directory
    (never a link) owned by the user, with no rehash on the hot path; `source.ensure` checks the `deps/`
    directory the same way before it fetches or installs (E1215). A shared CI cache restored from jobs that
    are not trusted is a decision to trust them; the guide says so.
40. Namespaces for a dependency's `build.lua` (2026-11-10, second review; refines D25): a package owns the first
    components of its own lock `modules` names; its short name counts only for a package that gives
    none. A repository called `evil/json` with modules of its own can no longer generate `json.extra` below
    `rxi/json`'s `json`.
41. `..` in names (2026-11-10, second review M1): the runtime and the stamp's check refuse only a whole `..`
    component (`..`, `../x`, `x/../y`, `x/..`) through one helper (`luna_path_has_parent`, `runtime.h`), so a
    package called `github.com/ana/a..b` works (it was dropped by `strstr(line, "..")`, the module was not
    found and the mirror was remade on every run); `names.dir` writes a directory that would be a whole `.` or
    `..` as `%2E`. A name with a newline cannot be one line of the stamp: the seal refuses it (and the lock
    refuses it as a module name already).
