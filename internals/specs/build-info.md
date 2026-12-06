# Spec: what a luna build knows about itself, and its version

Status: **implemented** (2026-12-06). read.txt points 2 and 3.

## Objective

Today the version is a `#define LUNA_VERSION "0.1.0"` in `src/cmd/main.c`, apart from `Luna.toml`'s
`[package] version`. Nothing records which commit a binary was built from.

The fix has two parts:
- One source of truth: `Luna.toml`'s `version`.
- One generated header with what the build knows, the same in both build paths: xmake, and the luna path
  (build.lua).

The version shows whether a binary is a release or a build of a commit.

## The header: `build/gen/luna_build.h`

It is generated, gitignored and not committed. It is written before luna is compiled, and only when its
content changes, so no-op builds stay no-op.

```c
#define LUNA_VERSION        "0.2.0-creciente+3f9c2a1"   /* the full version (below) */
#define LUNA_VERSION_BASE   "0.2.0"                     /* Luna.toml's version */
#define LUNA_CHANNEL        "creciente"                 /* "" for a release */
#define LUNA_COMMIT         "3f9c2a1e…"                 /* full sha, "" outside git */
#define LUNA_LUA_VERSION    "5.1.5"
#define LUNA_LLVM_VERSION   "22.1.x"                    /* from scripts/alpine.lock */
#define LUNA_TARGET         "x86_64-unknown-linux-musl"
```

- **No date and no time:** a timestamp would break reproducible builds and the bootstrap's gen 2 ==
  gen 3.
- **The commit:** read from `.git` as plain files, never by running git (luna runs no host program, and
  build.lua's sandbox reads files).
  - **The sha:** `HEAD`, then the ref it names, loose or in `packed-refs`.
  - **Release or not:** a tag `v<base>` under `refs/tags/` (loose or packed) that points at that sha.
  - **No `.git`** (a source tarball): the commit is "" and the version is the base.
- **Two generators, one result:**
  - `scripts/lib/build_info.lua` is shared by build.lua and xmake's script.
  - `luna task parity` checks that both paths write the same header.
- **`src/cmd/main.c`:** it includes the header instead of defining the version.
  - `luna version` prints `luna 0.2.0 creciente (3f9c2a1)`.
  - `luna version --verbose` prints every field.
  - `luna.cmd.native` exposes them as a table for luna's own Lua (`--llms`, `--tour`).

## The version: the waxing moon

- **A release** is plain SemVer: `0.2.0`.
- **A build of a commit that is not a release** is `0.2.0-creciente+3f9c2a1`:
  - `0.2.0` is the version being worked towards (Luna.toml);
  - `creciente` (*waxing*: the moon growing towards full) marks a build on its way to a release;
  - `+3f9c2a1` is the commit.
- **Why this form:**
  - It is valid SemVer, so it sorts below `0.2.0`, as a pre-release should, and @std.semver and
    package tools read it.
  - It reads well in any language.
  - It keeps luna's theme without being a joke.
- **Release channels:** the moon's phases name them as they come (`creciente` for builds of a
  commit). Release names themselves are read.txt's point 6.4, decided with the user.

## Testing strategy

- Unit tests of `scripts/lib/build_info.lua` on fixture `.git` directories:
  - a loose ref;
  - a packed ref;
  - a detached HEAD;
  - a release tag, loose and packed;
  - no `.git`.
- `luna version` and `--verbose` in tests/project or tests/build.
- Parity: both paths, the same header.
- The bootstrap: gen 2 == gen 3. C changes, so it runs once, at the end.

## Decisions taken during implementation

1. **One module, two loaders.** `scripts/lib/build_info.lua` has no requires and reads files through an
   `fs.read` table. xmake's Lua 5.4 sandbox has no `load`, `loadfile` or `_G`, and `import` keeps a module's
   globals, not its returned table: the module also copies its functions into `_ENV` (nil in luna's Lua 5.1).
   `scripts/xmake/luna_build.lua` writes the header from `before_build`, only when the text changes.
2. **The luna path writes the header into `build.out`**, not the tree, and compiles `main.c` apart with that
   directory as an include; the unit record names it `build/gen`, so `luna task parity` sees the same
   include as xmake's (`add_files("src/cmd/main.c", {includedirs = "build/gen"})`, which keeps the other files'
   flags unchanged) and compares the header text too.
3. **Inputs of the header:** Luna.toml (`[package] version`), `scripts/alpine.lock` (`llvm-tag`),
   `deps/lua-5.1.5/src/lua.h` (`LUA_RELEASE`), the host bundle's name (the target) and `.git`. A missing
   Luna.toml version, llvm-tag or lua.h is an error, never a guess.
4. **Git, as plain files:** `HEAD` (a ref or a sha), the ref loose or in `packed-refs`, a `.git` file
   (`gitdir:`, with `commondir`) for worktrees. A release is a tag `v<base>` at HEAD's commit: loose
   lightweight, packed lightweight, or packed annotated (its `^` peeled line). A loose annotated tag would
   need the object database (compressed): it does not count, and the build is a `creciente` one.
5. **Short forms.** `luna version` and `luna --version` print the same line: `luna 0.1.0 creciente (3f9c2a1)`,
   `luna 0.1.0 (3f9c2a1)` for a release, `luna 0.1.0` without a commit (the 7 first characters of the sha).
   The backend API moved to `--verbose`, whose field names are not translated (scripts read them).
   `luna.cmd.native.version` is the full version and `luna.cmd.native.build` the table of fields
   (`version`, `base`, `channel`, `commit`, `lua`, `llvm`, `target`).
6. A working tree with uncommitted changes is not marked: that needs the index, and git is never run.

7. **A repository that cannot be followed is `unknown`.** A `.git` that is there but whose commit cannot be
   found (a worktree's git directory refused by build.lua's sandbox, the reftable format, an unborn branch, a HEAD
   that names nothing, a cycle of refs) never gives a plain release: the channel is `unknown`, the version
   `<base>-unknown`, the commit empty, and the build says why (`build.warn` on the luna path, `wprint` in xmake).
   No `.git` at all (a tarball) stays the plain base. The fs table has `exists` for this.
8. **The worktree on the luna path.** build.lua reads the worktree's git directory (outside the project) through
   `@std.fs`, which is how the sandbox asks for the read: a terminal gets the prompt, otherwise the refusal
   (`nil, message, "permission"`) is kept and shown in the warning, which names `--allow-read=<git directory>`. With
   the permission granted both paths give the same header (parity); without it the luna path says `unknown`
   and does not guess.
9. **Hardening.** Symbolic refs are followed five deep (git's limit), then unresolved. A ref must be `refs/…` with no `.`, `..`,
   empty, control or backslash components, so `ref: ../../x` is never read. A sha is exactly 40 or 64 hex
   characters (also in `packed-refs` and for peeled lines). The tag name `v<base>` is only looked up when the base is made of
   letters, digits and `.+-`. The header's quoting escapes `\`, `"`, line breaks, tabs and any other control (octal).
