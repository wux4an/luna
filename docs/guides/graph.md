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

Each module hangs under the first module that required it, in the order of the `require`s. `↑` marks a module that is already shown above, `↺` a require that closes a cycle (the cycles are listed with their whole path at the end), and `◆` a module with native code. A library's modules show the package between brackets. Add `--std` to expand `@std`: its modules, their internal parts and native cores. `--depth 2` cuts the tree at two levels.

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

An image needs `-o file` or a pipe: `luna graph --format svg -o modules.svg`. The SVG has no scripts, follows the light and dark theme, and every module is a group with a title that shows its path and size when you hover it.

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

`--sizes` adds two columns: what each module adds to a binary, and what removing it would save, which counts only what nothing else still requires. Lua modules weigh their bytecode and native `@std` modules their compiled object for the target. Pick them with `-t` and `-O` as in `luna build`.

```text
                                                                             own size  if removed
src/main.lua                                                                    474 B     70.0 KB
├── greet                                                                       471 B
│   ├── util                                                                    220 B
│   └── @std.tablex                                                           27.5 KB
└── @std.int64 ◆                                                              41.3 KB

runtime (the Lua VM): 451.1 KB
modules: 70.0 KB
```

## See the packages

`luna graph --deps` shows the packages of `Luna.lock`, each with its pinned version and the modules it provides, under the packages that require it.

## In the documentation site

`luna doc` adds a page named "The module graph" to the site of a project with an entry: the SVG and the tree as text, with each name linked to the page of its module.
