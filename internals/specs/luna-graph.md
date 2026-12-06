# Spec: `luna graph`, the module viewer

Status: **draft** (2026-12-05). Roadmap: item 6.2 of `tasks/roadmap.md`. The user's note: a viewer like the
tools that emit a DOT file, "but our own, as we want", plus "a dependency tree printable in the CLI, a tree
of the project, how each piece joins".

## Objective

Show how a program's pieces fit, from the same scan `luna build` does on bytecode (literal `require`s,
never text):
- the modules and who requires whom;
- the @std modules and their native parts;
- the dependencies' packages;
- cycles;
- what each piece adds to a binary.

Draw it in the terminal and as an image luna makes itself (SVG), and give it as DOT and JSON for other
tools.

Who: anyone reading an unfamiliar project, trimming a binary, or untangling requires; agents (`--format
json`).

## Command line

```
luna graph [entry] [flags]
  --format tree|grouped|dot|json|svg|treemap
                               default tree (terminal); grouped: the project's modules, then packages and
                               @std in blocks with who uses them; svg and treemap are images luna draws
  --layout down|right|radial   for svg (default down: layers top to bottom)
  --style box|dot              for svg: boxes with a stripe of the kind's colour (default), or a dot and the name
  -o, --output <file>          write there (default: stdout; svg needs -o or a pipe)
  --std                        expand @std: its modules, their internal parts and native cores
  --deps                       the packages tree (Luna.toml → Luna.lock), not modules
  --sizes                      what each module adds to a binary: -t/-O as luna build takes them
  -t, --target os/arch         for --sizes (default the host)
  -O, --optimize speed|size|debug   for --sizes (default speed)
  --focus <module>             only what <module> depends on and what uses it
  --depth N                    cut the tree at N levels
```

- **Entry, like `luna build`:**
  - a file;
  - or the project's entry, with `[build]`'s `entry` and the build script's generated modules;
  - a project with `entry = false` and no file: E15xx with the hint to pass a file.
- **The terminal tree.**
  - **Layout:** the entry first, each module under the module that first required it, in require
    order.
  - **Repeats:** a module met again prints as `name ↑` (already shown above), never expanded twice.
  - **Cycles:** each is drawn with `↺` and listed at the end with its whole path (`a → b → a`).
  - **Markers:** dependencies' modules are marked with their package (`[github.com/x/y]`), @std modules
    are dimmed, and native parts are shown as `◆`.
  - **Width and colour:** the tree fits the terminal's width and follows its colour depth, through
    @std.tty.
  - **Warnings:** non-literal requires are listed as warnings at the end, as `luna build` lists them.
- **`--sizes`** builds nothing that is not already in the build cache.
  - **Lua modules:** the size of their bytecode as `luna build` embeds it.
  - **Native @std modules:** the size of their objects for the target and mode. They come from the
    cache, and are compiled into it when missing, as `luna build` would.
  - **Totals:** per module, its own size. Per subtree, what removing it would save: only what nothing
    else still requires.
- **`--deps`:** packages from Luna.lock, each with the version it is pinned at, under the packages that
  require it, and the modules each one provides.
- **DOT and JSON** carry the same graph:
  - **nodes:** a module with its kind (`lua`, `std`, `native`, `dependency`), path, package and size;
  - **edges:** require edges in order, each with the line of its `require`;
  - **cycles.**

  JSON has a `version` field.

## The user's choices (2026-12-06)

From the previews (luna graph previews artifact): the terminal tree with branches is the default and the
grouped view is selectable (`--format grouped`, "quite useful"); every SVG layout is selectable
(`--layout`), boxes and dot-and-name both (`--style`); sizes as aligned columns of numbers, the treemap
when asked (`--format treemap`). A module's relations are worded `depends on` and `used by` (never
"requires"/"required by" in the output: `--focus` prints `used by` above and `depends on` below).

## The SVG, drawn by luna

- **Layout:** layered (Sugiyama style), top to bottom (`down`) or left to right (`right`); `radial` puts the
  entry in the centre and each layer on a ring.
  - layers by longest path from the entry, with cycles broken at the edge that closes them;
  - order inside a layer by barycentre sweeps;
  - straight or one-bend edges.
- **Look (`--style box`, the default):** boxes sized to their labels (widths from the font's advance widths, kept in a table). The
  colours and the font are luna doc's site's: its eight greys and one accent, with dark and light from
  `prefers-color-scheme`. Cycles are drawn in the accent.
- **The file:** self-contained, with no scripts. Every node is a `<g>` with a `<title>`, so hovering
  shows path and size.
- **In luna doc's site:** a project's site gains a "Modules" page with the SVG and the tree as text
  (`luna doc` builds it). The module names on that page link to their documentation pages.

## Project structure

```
src/cmd/graph/graph.lua     the cli.command: flags → the pipeline
src/cmd/graph/model.lua     the graph from resolve (nodes, edges, cycles), --focus, --depth (pure)
src/cmd/graph/sizes.lua     bytecode and native object sizes from the build cache, removal savings
src/cmd/graph/tree.lua      the terminal tree
src/cmd/graph/dot.lua       DOT; json through @std.json
src/cmd/graph/svg.lua       layout + SVG
src/cmd/build/resolve.lua   records the require edges (with lines) it already walks; no behaviour change
src/cmd/doc/site/...        the Modules page
tests/graph/                unit (model, cycles, focus, layout invariants, savings) and end to end (fixture
                            projects: plain, cycles, @std natives, a dependency, build.lua's modules)
```

## Testing strategy

- **Model.**
  - Edges and their order, repeats, and cycles of 2 and of 3 modules.
  - `--focus` and `--depth`.
  - Non-literal requires.
  - Dependencies' packages.
- **Sizes.** A module's own size, and savings that never count a module that another one still
  requires.
- **Layout invariants:** no two boxes overlap, every edge goes down except the edges that close a
  cycle, the result is the same for the same input, and an SVG is valid XML (checked with @std.xml).
- **Snapshots** of the tree, the DOT and the JSON for the fixtures (@std.test snapshots).
- **End to end:** each format, `-o`, a project's entry, `--deps` with a lock, and the doc page.
- Tests run with an empty environment and test selection (internals/specs/test-selection.md): only
  this suite while working on it.

## Boundaries

- Always: the graph comes from bytecode (resolve), never from text; drawn without Graphviz or any host
  program.
- Ask first: an interactive HTML viewer (zoom, search) beyond the static SVG.
- Never: run the program to find its modules.

## Decisions

1. `luna graph` is a command of its own, not a flag of `luna build` (2026-12-05): it serves reading and
   docs too, and `luna build`'s report stays short.
