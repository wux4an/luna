---
title: See how the modules fit
order: 25
---

# See how the modules fit

`luna graph` shows how a program is made of modules: which module depends on which, what comes from `@std` and from your libraries, where the cycles are and what each piece adds to a binary. It reads the same literal `require`s that `luna build` finds on the bytecode, so it never runs your program.

## Read the tree

With no arguments `luna graph` draws the project's entry and what it requires. A file works too: `luna graph app.lua`.

```text
src/main.lua
├── greet
│   ├── util
│   └── @std.tablex
├── util ↑
├── @std.tablex ↑
└── @std.int64 ◆
```

Each module hangs under the first module that required it, in the order of the `require`s. `↑` marks a module that is already shown above, `↺` a require that closes a cycle (the cycles are listed with their whole path at the end), and `◆` a module with native code. A library's modules show the package between brackets. Add `--std` to expand `@std`: its modules, their internal parts and native cores. `--depth 2` keeps what is at most two requires from the entry, counted by the shortest path (what the entry requires itself always stays at 1); a module that lost what it requires ends in `…`. Dim marks say `generated` for a module `build.lua` made and `not fetched` for a dependency whose files are not on disk. The tree fits the terminal's width: a long name is cut with `…` and a deep chain folds its indentation into `…(+N)`.

## Choose a format

`--format` picks how the graph is written:

| Format | What you get |
|---|---|
| `tree` | the tree above, the default |
| `grouped` | the project's modules, then the packages and `@std` in blocks, with who uses them |
| `dot` | Graphviz DOT, for other tools |
| `json` | the same graph with `version`, `nodes`, `edges` (with the line of each `require`) and `cycles`, for programs and agents |
| `svg` | a picture luna draws, with `--layout down\|right\|radial` and `--style box\|dot` |
| `treemap` | an SVG whose rectangles are the size each module adds to a binary |

An image needs `-o file` or a pipe: `luna graph --format svg -o modules.svg`. The SVG has no scripts, follows the light and dark theme, and every module is a group with a title that shows its name, package and path when you hover it, and with `--sizes` its size and what removing it saves.

## Find who uses a module

`--focus` keeps what one module depends on and what uses it:

```text
used by
├── greet
│   └── src/main.lua
└── src/main.lua ↑

util
depends on
  nothing
```

## See what each module weighs

`--sizes` adds two columns: what each module adds to a binary, and what removing it would save, which counts only what nothing else still requires. Lua modules weigh their bytecode and native `@std` modules their compiled object for the target. Pick them with `-t` and `-O` as in `luna build`; they only mean something with `--sizes` (or `--format treemap`), and without it they are a usage error.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B       471 B
│   ├── util                                                                    220 B       220 B
│   └── @std.tablex                                                           27.5 KB     27.5 KB
└── @std.int64 ◆                                                              41.3 KB     41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## See the packages

`luna graph --deps` shows the packages of `Luna.lock`, each with its pinned version and the modules it provides, under the packages that require it. A package already shown is marked `↑`, one that leads back to a package above it `↺`, and one the lock does not have `(not in Luna.lock)`. A project that declares `[dependencies]` but has no `Luna.lock` gets an error that points at `luna tidy`.

## What to know

- `luna graph` never fetches. It reads `Luna.lock` and what `.luna/deps` holds: a dependency whose files are not there is a node marked `not fetched` (`luna tidy` fetches them). It writes nothing under `.luna/` itself; only the project's `build.lua` runs, as in `luna build`.
- Every literal `require` is an edge, also one inside a function, so a lazy `require` (the kind that avoids a cycle at load time, like the one between `@std.tty` and `@std.color`) shows up as a cycle.
- A module that cannot be found, or a file that does not compile, stops the graph with the error `luna build` would give.
- `-o` never overwrites a module of the program.

## In the documentation site

`luna doc` adds a page named "The module graph" to the site of a project with an entry: the SVG and the tree as text, with each name linked to the page of its module.
