# Roadmap

The order of the big pieces of work, as the user set it. Each piece
follows the usual path: a spec in `docs/specs/`, a plan and a task list
in `tasks/`, then TDD.

## Milestones

| Milestone | What it means |
|---|---|
| **Now** (pre-alpha) | The toolchain and every command, one after another (below) |
| **Beta** | A rough but working version of everything: every command of the product spec, the rest of `@std` (rounds 5 and 6, tasks/std-maps.md) |
| **V1 pre-release** | Performance and polish (docs/specs/v1-performance.md: Lua 5.4 first) |

"Pre-release 2", the old name of the milestone after this one, is now
**beta**.

## Order

1. ✅ `@std` rounds 1–4 (tasks/std-maps.md; maps and plans in `archive/`).
2. The language tools, in this order:
   1. `luna lint`
   2. `luna fmt`
   3. `luna lsp`
   4. `luna doc`
3. The project tools, in this order:
   1. `luna task` (`[tasks.<name>]` in `Luna.toml`: `script`, `desc`, `depends`)
   2. `luna tidy`
   3. `luna add` (`[dependencies]`, `Luna.lock`; maybe LuaRocks)
4. Then, as before: the CLI framework (luna's CLI on `@std.cli`) and the
   documentation site.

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
`~/.luna/`. Luna never runs another program and has no Lua 5.1 parser of
its own yet, so how each tool gets one (written in Lua on `@std.peg`, a
library such as luacheck's, a C library) is the first question of the
`lint` spec.
