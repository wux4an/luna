---
title: Set up your editor
order: 40
---

# Set up your editor

`luna lsp` is a language server. An editor that speaks the Language Server Protocol starts it with the command `luna lsp`, and then the editor gets luna's diagnostics, formatting and completion. The editor needs no other setting. Luna reads the rest from the project's `Luna.toml`, and it writes nothing into the project.

By the end, your editor shows luna's diagnostics as you type. The sections below cover Helix, Neovim and VS Code.

## What your editor gets

- **Diagnostics as you type.** They have the codes and levels of `luna lint`. Set the levels in `[lint]` of `Luna.toml`.
- **Formatting** with `luna fmt`, using the `[fmt]` section of `Luna.toml`. The editor's own indent options do not apply.
- **Quick fixes.** Each fix of `luna lint --fix` is one, and so are the actions that LuaLS offers.
- **Completion, hover, go to definition, references, rename, signature help and inlay hints.** They come from LuaLS, across the project's files and [`@std`](../std/index.md).
- **Templates** in `.lt` files, written with [`@std.template`]. The Lua inside the `<% %>` tags works at the template's own lines and columns. Typed inputs (`---@param`) and helpers (`---@helper`) work too. A tag left open is an error at once.
- **Changes to `Luna.toml` apply at once,** without a restart of the server.

The root of a project is the folder that holds `Luna.toml`, or the folder the editor opens.

## Helix

Add the language and the server to `~/.config/helix/languages.toml`:

```toml
[[language]]
name = "lua"
roots = ["Luna.toml"]
auto-format = true
language-servers = ["luna-lsp"]

[[language]]
name = "lua-template"
scope = "text.html.luatemplate"
file-types = ["lt"]
grammar = "embedded-template"
injection-regex = "lua-template"
roots = ["Luna.toml"]
block-comment-tokens = { start = "<%#", end = "%>" }
indent = { tab-width = 2, unit = "  " }
language-servers = ["luna-lsp"]

[language-server.luna-lsp]
command = "luna"
args = ["lsp"]
```

Template files use the same syntax as ERB and EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` and `-%>`). Helix's tree-sitter grammar `embedded-template` parses them. For highlighting, the template language reuses the EJS queries for the tags, and it injects HTML and Lua. Create `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Then create `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Run `hx --health lua-template`. It should list `luna` and the highlight queries.

## Neovim (0.11 or later)

Put this in your configuration. It registers the template file type, starts `luna lsp` for Lua and template files, and formats each Lua buffer with `luna fmt` when you save it:

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Highlighting: tree-sitter's embedded_template (`:TSInstall embedded_template html lua`)
-- and the injections below.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Format on save with luna fmt (through the server).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim looks up queries by language, not by file type. So the injections go in `~/.config/nvim/queries/embedded_template/injections.scm`. This file replaces the one that nvim-treesitter ships, so ERB files also get Lua injected. The queries are not yet tested in Neovim. They are the Helix ones:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

If `lua_ls` is enabled too, disable it in luna's projects. Both servers would report every problem twice.

## VS Code

luna publishes no extension. Any extension that starts a language server from a command works. Give it `luna lsp` as the command for the `lua` language and for `*.lt` files. Associate `*.lt` with a language of its own, or with `html` for highlighting.

Turn off the Lua extension's own server (its `Lua.enable` setting) in luna's projects. Otherwise both servers report every problem.

## HTML in templates

`luna lsp` knows the Lua inside a template, but not its HTML. A request outside the tags gets no answer. For the HTML, attach an HTML language server to `.lt` files next to `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` in the `lua-template` language.
- Neovim: add `"luatemplate"` to the `filetypes` of your HTML server.

Next: [What next](next.md).
