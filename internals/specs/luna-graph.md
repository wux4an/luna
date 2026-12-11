# Spec: `luna graph`, the module viewer

Status: **implemented** (2026-12-06). Roadmap: item 6.2 of `tasks/roadmap.md`. The user's note: a viewer like the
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
  -t, --target os/arch         for --sizes (default the host); without --sizes (or treemap) a usage error
  -O, --optimize speed|size|debug   for --sizes (default speed); same rule as -t
  --focus <module>             only what <module> depends on and what uses it
  --depth N                    keep what is at most N requires from the entry (from the focused module with --focus)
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
  - **Width and colour:** the tree fits the terminal's width (80 off a terminal) and follows its colour depth,
    through @std.tty: a label is cut with `…` by display width, and a deep chain folds its indentation past
    half the width into `…(+N) ` (N the levels folded).
  - **Marks:** `…` a module that lost what it requires to `--depth` (JSON `truncated: true`, DOT `truncated=true`);
    `generated` a module `build.lua` made (JSON `generated: true`); `not fetched` a dependency whose tree is not on
    disk (JSON `missing: true`).
  - **Warnings:** non-literal requires are listed as warnings at the end, as `luna build` lists them.
- **`--sizes`** builds nothing that is not already in the build cache.
  - **Lua modules:** the size of their bytecode as `luna build` embeds it.
  - **Native @std modules:** the size of their objects for the target and mode. They come from the
    cache, and are compiled into it when missing, as `luna build` would.
  - **Totals:** per module, its own size. Per subtree, what removing it would save: only what nothing
    else still requires. "if removed" is always printed (never blank) and is the same number in the tree and the JSON.
- **`--deps`:** packages from Luna.lock, each with the version it is pinned at, under the packages that
  require it, and the modules each one provides. A package already shown is `↑`, one that leads back to a package
  above it `↺`, and one the lock does not have `(not in Luna.lock)`. `[dependencies]` without a `Luna.lock` is E1506
  (run `luna tidy`).
- **Errors that stop the graph:** a module that cannot be found or a file that does not compile stops it, as it
  stops `luna build` (E03xx, E01xx). Every literal `require` is an edge, including those inside functions
  (a lazy `require` such as @std.tty's of @std.color is a cycle here).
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

## Colours in the terminal

The demo the user chose (the "luna graph previews" artifact) paints one colour per kind. Decision 22 below.

| What | Style |
|---|---|
| the project's modules | bright blue |
| dependencies (and their `[package]`) | green |
| `@std` modules | dim |
| the native mark `◆` | magenta |
| a cycle: the closing edge `name ↺`, the `cycles:` heading and its paths | red |
| a repeat `name ↑`, the tree's lines, the relation words `used by` and `depends on`, the relation lists of the grouped view, the sizes' header, tags (`generated`, `not fetched`) | dim |
| the grouped view's block titles | bold |
| the sizes' numbers | bold |
| the `non-literal requires:` heading | bold yellow |

## The SVG, drawn by luna

- **Layout:** layered (Sugiyama style), top to bottom (`down`) or left to right (`right`); `radial` puts the
  entry in the centre and each layer on a ring.
  - layers by longest path from the entry, with cycles broken at the edge that closes them;
  - order inside a layer by barycentre sweeps;
  - straight or one-bend edges.
- **Wide layers wrap:** a layer wider than 1400 px (across) is cut, in order, into rows (`down`) or columns
  (`right`), 14 px apart, each placed on its neighbours' mean as before.
- **Look (`--style box`, the default):** boxes sized to their labels (widths from the font's advance widths, kept in a table). The
  colours and the font are luna doc's site's: its eight greys and one accent, with dark and light from
  `prefers-color-scheme`. Cycles are drawn in the accent.
- **The file:** self-contained, with no scripts. Every node is a `<g>` with a `<title>`: the name, the package
  and path, and with `--sizes` its own size and what removing it saves. The light colours are presentation attributes
  of each element (so Inkscape, ImageMagick and image libraries draw it right); the stylesheet holds only the dark
  theme's colours.
- **In luna doc's site:** a project's site gains a "Modules" page with the SVG and the tree as text
  (`luna doc` builds it). The module names on that page link to their documentation pages.

## Project structure

```
src/cmd/graph/graph.lua     the cli.command: flags → the pipeline
src/cmd/graph/model.lua     the graph from resolve (nodes, edges, cycles), --focus, --depth (pure)
src/cmd/graph/sizes.lua     bytecode and native object sizes from the build cache, removal savings
src/cmd/graph/tree.lua      the terminal tree
src/cmd/graph/dot.lua       DOT; json through @std.json
src/cmd/graph/layout.lua    layers, order, positions (pure: the invariants are tested on it)
src/cmd/graph/svg.lua       the graph drawn as SVG (box and dot styles, down, right, radial)
src/cmd/graph/treemap.lua   the treemap, an SVG of squarified rectangles
src/cmd/graph/page.lua      the Module graph page of luna doc's site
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
2. Edges come from `resolve.program` (`program.edges`: `{from, to, line}` in require order, `to` canonical:
   `@std.x` for `std.x`, `@std.x.native` for a core); the entry's `from` is its chunkname. The graph's node
   ids are the module names as required, the entry's file path relative to the root (`src/main.lua`) and
   `@std.<name>[.<part>]`. A module required twice by one file is one edge, with the first line.
3. Kinds: `lua` (also build.lua's generated modules, `generated = true`), `std` (an @std module written in Lua),
   `native` (an @std module or core that is C, and build.lua's native modules), `dependency` (a module under the
   project's own `.luna/deps/`, found by its root-relative chunkname, its package and version from `Luna.lock`). A std
   module with a native core, and each of its parts, is kind `native` in every format (JSON, DOT dashed, the tree's
   `◆`); `--std` shows the core as a node of its own.
4. Without `--std` the graph keeps the @std modules some project module requires itself. The size of the parts
   that hide (cores, internal modules) is added to the module they belong to (the visible one whose name is
   the longest prefix); "if removed" is the savings computed on the whole graph, so it counts what only that
   module pulls in.
4b. Without `--std` the savings are computed again on the graph that is shown (after the hidden parts were folded
   in), so a module never saves less than it adds. A native module's one object is counted on one node, the same
   whatever the order of the graph: the core (`@std.<m>.native`), else the module, else its first part.
5. Savings are computed by removing a node and measuring what stays reachable from the entry: exact, and fast
   enough (hundreds of nodes). A cycle's modules go with the one that leads into it.
6. `--depth N` keeps the nodes at most N requires from the entry by their shortest path (a breadth first walk,
   2026-12-07; before, the depth in the tree of first requires dropped a module that the entry requires itself
   when an earlier module required it too). `--focus` is applied first, and then the count starts at the focused
   module and goes both ways (what it depends on, and what uses it). Nodes beyond are dropped from every format; a
   node that lost what it requires is marked `…` (tree and grouped), `truncated: true` (JSON) and `truncated=true`
   (DOT), and in the focused tree's "used by" side a node that lost its users. A line that only refers to a module
   shown elsewhere (`↑`, `↺`) never ends in `…`. `--focus` takes ids, `std.x`, a file path or a name without
   `.lua`; an unknown one is E1503. The tree places a kept module under its first kept requirer, so it can be drawn
   deeper than N when the shorter path's requirer comes later.
7. JSON and DOT are written in a fixed order (nodes in first-met order, edges in require order); `@std.json`
   does not order keys, so `dot.json` writes the text itself with `json.encode` for each value.
8. Layout: layers are the longest path over the edges that do not close a cycle (found by a depth first walk
   in require order); long edges go through one dummy per layer; six barycentre sweeps order each layer; the
   position across a layer is the mean of a left-pushed and a right-pushed placement (both keep every gap, so
   the mean does), eight sweeps. `right` is the same layout with the axes swapped (a box's height is its
   extent across layers). `radial` puts layer k on a ring wide enough that neighbouring boxes' circumscribed
   circles do not touch; a layer 0 with one node is the centre. Edges that close a cycle are a curve that
   leaves and returns beside the boxes (a straight line in `radial`).
9. The font is JetBrains Mono (the site's code font): every glyph is 600/1000 em, East Asian wide characters
   take two cells; `layout.ADVANCE` is the table. The fallbacks (Menlo, Consolas) are within a few percent.
10. The SVG's colours are the site's greys with one accent (the cycles); a kind is the stripe's grey
    (lua darkest, dependencies, then @std and natives lightest). Dark and light follow `prefers-color-scheme`
    and the site's `data-theme`. Its classes start with `lg-` so it can sit inside a page.
11. The treemap's area is `own` (what the module adds); the runtime's object is shown apart in the tree (`runtime
    (the Lua VM)`), not in the treemap.
12. `--sizes` compiles a native @std module's object into the cache when it is missing, as `luna build` would
    (the same `runtime.std_object`), and runs build.lua for the host like `luna build` does (project mode only).
13. The terminal's width comes from `tty.size`, else `COLUMNS`, else 80; a label that does not fit is cut with an
    ellipsis; colour follows `tty.colors` (none with `-o`).
14. The header says "own size" and "if removed" (English text chosen so the six translations fit the width rule).
15. The doc site's page (`modules.html`, linked in the nav next to Index) exists for a project with a Lua entry
    that resolves; it reads build.lua's modules from `.luna/build/modules` and runs nothing. The module names
    link to the page of a documented module with that name.
16. `--deps` shows `tree`, `dot` or `json`; it takes no file, `--sizes`, `--focus`, `--std` or `--depth`. The
    project's own `[dependencies]` are the roots; a package already shown is marked `↑`.
17. Names (2026-12-07): `model.build` gives each node a `display`, unique and clean (`model.show`: invalid UTF-8 is
    U+FFFD; C0, DEL and C1 controls and the bidirectional overrides are `\x1b`, `\u{202e}`); the tree, grouped view,
    cycles footer, warnings, SVG, treemap, the doc page and DOT use it. JSON keeps each name exact, with an invalid
    byte written `\xNN` so the output is UTF-8. A DOT label is `"` + the escaped name + a DOT `\n` + the escaped
    package + `"`, never a pass over the user's text. The treemap cuts labels with `@std.utf8.truncate`.
18. `luna graph` never fetches (2026-12-07). It reads `Luna.lock` and what `.luna/deps` holds (`internal.mirror_valid`);
    when the mirror is not luna's valid one, the lock's modules are `absent` for resolve (`resolve.program` option):
    nodes of kind `dependency` marked `missing` (`not fetched`), with a hint (`luna tidy`). It creates nothing under
    `.luna/` itself. build.lua does run in project mode, as for `--sizes` (decision 12): its modules are part of the
    program and it is sandboxed; it is the only thing that may write there.
19. `-o` refuses (E1505) a file that is the entry or any module of the program, by real path (a link to it too), and in
    `--deps` the project's `Luna.toml` and `Luna.lock`. `-t` and `-O` without `--sizes` (or `--format treemap`) are a
    usage error, like `--layout` without svg.
20. `--deps` (2026-12-07): the roots are the project's `[dependencies]`, sorted; without a lock that has to exist
    (`[dependencies]` but no `Luna.lock`) it is E1506; a root the lock lacks is `(not in Luna.lock)` (JSON `unlocked`);
    a cycle among packages is `↺`; DOT quotes through `dot.quote`. A module in two packages belongs to the first by
    name (`model.package_of`).
21. The SVG's colours are presentation attributes (the light theme) on each element; the stylesheet holds only
    the dark overrides (`prefers-color-scheme` and `data-theme`), with explicit colours, no variables. The treemap and the
    doc page's SVG use the same.
22. Terminal colours (2026-12-11): `luna.cmd.graph.tree` paints through `@std.color` with the depth `tty.colors` gives
    (the table in "Colours in the terminal"); depth 0 (a pipe, `NO_COLOR`, `TERM=dumb`, `-o`) writes exactly the plain
    text, so the snapshots are unchanged and `tty.strip` of a painted view equals the plain one (tested for the tree,
    the cycles, the sizes and the grouped view). A line cut to the width is painted as one piece in its kind's colour;
    the markers `luna doc`'s page wraps are unaffected (it asks for depth 0).
