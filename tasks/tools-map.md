# Capability map: the language tools (`lint`, `fmt`, `lsp`, `doc`)

Status: **approved** (2026-10-19); `luals` is done. Order: [`roadmap.md`](roadmap.md).

## Objective

The four commands that read Lua source stand on **LuaLS**
(lua-language-server), compiled by luna itself from its sources, as Rust
has rust-analyzer apart from cargo. Nothing is written from scratch where
LuaLS already does it, and nothing comes prebuilt: luna compiles LuaLS's
C and C++ (Lua 5.5, bee.lua, lpeglabel, EmmyLuaCodeStyle) with `luna cc`
and `luna c++` for every target it has, so the tools follow luna to any
target it gains (Windows, macOS, the BSDs, which bee.lua already supports).

Checked on 2026-10-19 (LuaLS 3.19.2, its release's sources with
submodules): the 96 C/C++ files compile with `luna cc`/`luna c++` for
x86_64 and, cross, for aarch64 and riscv64; the static binary (2.1 MB
stripped) runs `--check` on luna's `src/` natively and under qemu.

## Map

| id | Responsibility | Depends on | Spec |
|---|---|---|---|
| `luals` ✅ | LuaLS built by luna for each target from pinned sources, installed in `lib/luna/tools/luals/`, run by luna (never the host's); `@std` as its library, `require("@std.x")` resolved; a way to run luna's own scripts inside it | — | [`luals.md`](../internals/specs/luals.md) |
| `luna-diagnostics` | A code for every error luna reports (syntax, runtime, modules, build, embed, projects, command line, tests, lints), rustc's layout, `luna --explain`, the generated index `internals/errors.md` | — | [`luna-lint.md`](../internals/specs/luna-lint.md) |
| `luna-lint` | LuaLS's checks and luna's own lints in Clippy's groups, `luna lint`, `--fix`; global like a middleware (build refuses error-level lints; a failing run or test is explained), off with `LUNA_LINT=off` or `--no-lint` | luals, luna-diagnostics, project | [`luna-lint.md`](../internals/specs/luna-lint.md) |
| `luna-fmt` | EmmyLuaCodeStyle (LuaLS's formatter) with one style, `--check` | luals | [`luna-fmt.md`](../internals/specs/luna-fmt.md) |
| `luna-lsp` ✅ | LuaLS as the server over stdio, configured by luna, with lint's diagnostics and fmt's style; `@std.template` files | luals, lint, fmt | [`luna-lsp.md`](../internals/specs/luna-lsp.md) |
| `luna-doc` ✅ | LuaLS's `--doc` export, with luna's script, rendered to the terminal, Markdown, HTML, `--serve`; doctests, the `doc` lints | luals, lint, test | [`luna-doc.md`](../internals/specs/luna-doc.md) |

Build order (the user's): luals → diagnostics → lint → fmt → lsp → doc.

## Decisions

1. **LuaLS only** (the user, 2026-10-19): no engine of our own, no
   luacheck. StyLua is out: it is Rust, which luna cannot compile.
2. **Companion programs:** luna never runs the host's programs; it runs
   its own companions, compiled by luna from pinned sources and installed
   with it. Every third-party C/C++ luna ships is compiled by luna's
   toolchain, so it cross-compiles with it.
3. LuaLS's files are never edited: what Luna adds (the library, the
   require resolution, diagnostics, scripts) is our own files next to
   them.
