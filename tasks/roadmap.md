# Roadmap

The order of the big pieces of work, as the user set it. Each piece
follows the usual path: a spec in `internals/specs/`, a plan and a task list
in `tasks/`, then TDD.

## Milestones

| Milestone | What it means |
|---|---|
| **Now** (pre-alpha) | The toolchain and every command, one after another (below) |
| **Beta** | A rough but working version of everything: every command of the product spec, the rest of `@std` (rounds 5 and 6, tasks/std-maps.md) |
| **V1 pre-release** | Performance and polish (internals/specs/v1-performance.md: Lua 5.4 first) |

"Pre-release 2", the old name of the milestone after this one, is now
**beta**.

## Releases

1. ✅ **Alba (0.1.0), the seed**: the pipeline's phases 1 to 4 (internals/specs/release-pipeline.md), published by `release.yml`.
2. **Lucero (0.2.0), the first beta**: phase 5 (the seed replaces docker) and 5b (the host port), then the same workflow.

## Order

1. ✅ `@std` rounds 1–4 (tasks/std-maps.md; maps and plans in `archive/`).
2. ✅ Internationalization: `@std.i18n`, @std.cli and luna's command line
   in the user's language, translations no wider than their English
   (internals/specs/std-i18n.md).
3. The language tools, on LuaLS compiled by luna (tools-map.md), in this order:
   1. ✅ `luna lint`, error codes and `luna --explain` (internals/specs/luna-lint.md, tasks/archive/lint/;
      `luna --explain` drawn on the terminal: internals/specs/explain-render.md)
   2. ✅ `luna fmt` (internals/specs/luna-fmt.md, tasks/archive/fmt/)
   3. ✅ `luna lsp` (internals/specs/luna-lsp.md, tasks/archive/lsp/; editors: internals/editors.md)
   4. ✅ `luna doc` (internals/specs/luna-doc.md, tasks/archive/doc/)
4. The project tools, in this order:
   1. ✅ `luna task` (`[tasks.<name>]` in `Luna.toml`: `script`, `luna`, `desc`, `depends`, `env`; internals/specs/luna-task.md, tasks/archive/task/)
   2. ✅ `build.lua` (a project's build script: `@std.build`, C with luna's compiler, a sandbox with Deno's permissions; internals/specs/build-script.md, tasks/build-script/). Later: luna's own repository as a luna project.
   3. ✅ `luna tidy` (internals/specs/dependencies.md, tasks/dependencies/)
   4. ✅ `luna add` (`[dependencies]`, `Luna.lock`; internals/specs/dependencies.md, tasks/dependencies/)
5. ✅ The CLI framework (luna's CLI is already on `@std.cli`) and the documentation site (`luna doc`, `luna --tour`): both done.
6. Ideas the user set down for later (each gets its spec first):
   1. ✅ **The REPL** (internals/specs/luna-repl.md, std-sandbox.md, tasks/repl/; guide docs/guides/repl.md): the best REPL there is. Multi-line input that knows
      when a statement is complete, Lite XL's colours as you type,
      completion from luna doc's model (@std, the project, locals),
      `:doc @std.fs.read` inline, history across sessions, results
      printed as readable tables, `await` of @std.async at the prompt,
      the project's modules loaded when started inside one. With it,
      code without a file: `luna -e 'print(1 + 1)'` (Python's `-c`) and
      `luna -` reading a program from stdin. The REPL runs the
      person's code on `@std.sandbox` (below); `-e` and `-` run as
      `luna run` does (internals/specs/luna-repl.md, std-sandbox.md,
      tasks/repl/).
   1b. **Tests that follow the change** (internals/specs/test-selection.md): a change runs only the tests it
      reaches (a reach map recorded by every run), `luna test` leaves a core free, `xmake` stops building the
      tour, `quick` and the bootstrap only at the end of a feature. Before the module viewer.
   2. ✅ **The module viewer** (internals/specs/luna-graph.md, guide docs/guides/graph.md): how a program's pieces fit, from the same
      `require` scan `luna build` does on bytecode. A tree in the
      terminal (`luna graph`, with @std modules and their native
      parts), cycles shown, what each module adds to a binary's size,
      and the graph as DOT for other tools, but drawn by luna itself
      too (a page of luna doc's site, an SVG), not left to Graphviz.
   3. ✅ **Symbiosis** (internals/specs/luna-bridge.md, tasks/bridge/, proposal tasks/symbiosis.md; guide
      docs/guides/bridge.md): luna beside engines that
      embed their own Lua (LÖVE, Cuberite, Neovim), reached from a
      plain `require("luna")` SDK in core Lua over named pipes:
      `luna bridge init|serve|add|bundle`, `@std.bridge` for luna-side
      code to call the engine, and `@std.sandbox` (Lua running Lua with
      limits, shared with the REPL). After `luna task` and `luna add`. Done; reviews of B8 pending.
   4. **Output polish**: `luna build`'s report and other outputs that are ugly or confusing, reviewed command by
      command (the user's note). `luna build` is done (internals/specs/build-output.md: phases, summary,
      `build.summary`); the other commands are still to review.

## The prototype

The earlier prototype, in Go, is at `/home/wux4an/Dev/lunabox/luna` (not
part of this repository). It had all of these commands; use it for the
behavior and the user experience, not for the code (AGENTS.md: implement
against the product spec):

| Command | In the prototype |
|---|---|
| `lint` | `internal/lint/lint.go`, `cmd/luna/subcmd/lint.go`: LuaLS's `--check`, diagnostics printed with the source line and a caret |
| `fmt` | `cmd/luna/subcmd/fmt.go`: StyLua; `--check` reports the files it would change |
| `lsp` | `cmd/luna/subcmd/lsp.go`: LuaLS with a generated `.luarc.json` and the `@std` stubs (`internal/toolchain/`) |
| `doc` | `internal/doc/` (`doc.go`, `markdown.go`, `html.go`, `serve.go`): docs from LuaLS annotations, to the terminal, Markdown, static HTML, and served with live reload |
| `task` | `cmd/luna/subcmd/task.go`: lists the tasks, runs one after its `depends` in order, refuses cycles |
| `add`, `tidy` | `internal/pm/pm.go`, `cmd/luna/subcmd/{add,tidy}.go`: dependencies in `Luna.toml`, a lock file, unused ones removed |

The prototype ran LuaLS and StyLua as programs it extracted to
`~/.luna/`. Luna keeps LuaLS but compiles it itself, for every target
(`luals` in [`tools-map.md`](tools-map.md)); StyLua (Rust) gives way to
LuaLS's own formatter.
