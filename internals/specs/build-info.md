# Spec: what a luna build knows about itself, and its version

Status: **draft** (2026-12-06). read.txt points 2 and 3.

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
