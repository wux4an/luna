# Editors

`luna lsp` is a language server on stdin and stdout
([spec](specs/luna-lsp.md)). An editor needs only to start it: Lua 5.1,
`@std`, where modules are found, lint levels and the style all come from
luna and the project's `Luna.toml`. luna writes nothing into the project.

What the editor gets:

- **Diagnostics as you type**, with `luna lint`'s codes and levels
  (`L3001`, `[lint.levels]`, `[lint].exclude`). `codestyle-check` (L6007)
  runs half a second after the last change when its level is not
  `allow`.
- **Formatting** with `luna fmt`: the project's `[fmt]`, sorted
  requires, and nothing written that would be another program. The
  editor's tab size and indent options are ignored.
- **Quick fixes**: `luna lint --fix`'s fixes, and LuaLS's actions
  (`---@diagnostic disable-next-line: <name>`).
- Everything else of LuaLS: completion, hover, go to definition,
  references, rename, signature help and inlay hints, across the
  project's files and `@std`.
- **Templates** (`.lt`, [`@std.template`](specs/std-template.md)): the
  same inside `<% %>` tags, at the template's own lines and columns,
  with typed inputs (`---@param`) and helpers (`---@helper`), and live
  errors for a tag left open (E0114).
- A change of `Luna.toml` applies at once, without restarting the
  server.

The root is the folder with `Luna.toml` (or the folder the editor opens).

**Highlighting of templates** needs no extension. `.lt` files use the
same syntax as ERB and EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>`,
`-%>`), so tree-sitter's `embedded-template` grammar parses them. The
editor injects HTML around the tags and Lua inside them (see each editor
below). Lua files are highlighted as Lua. Editors that support LSP's
semantic tokens also get LuaLS's; Helix 25.01 does not support them.

## Helix

`~/.config/helix/languages.toml`:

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

For highlighting, the template language reuses EJS's queries for the
tags and injects HTML and Lua. `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

`~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

`hx --health lua-template` should show `luna` and the highlight
queries.

## Neovim (0.11+)

```lua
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

Neovim keys queries by language, not file type, so the injections go in
`~/.config/nvim/queries/embedded_template/injections.scm`. That replaces
nvim-treesitter's own file, so ERB files then get Lua injected too. Not
tried by hand yet (Helix was):

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

If `lua_ls` is enabled as well, disable it for luna's projects: the two
would report every problem twice.

## VS Code

luna publishes no extension. Any extension that starts a language
server from a command works: give it `luna lsp` as the command, for the
`lua` language and for `*.lt` files (associate `*.lt` with a language of
its own, or with `html` for highlighting). Turn off the Lua extension's
own server (sumneko's `Lua.enable = false`) in luna's projects, or both
servers report every problem.

## HTML in templates

`luna lsp` knows the Lua of a template, not its HTML: a request outside
the tags gets no answer. Attach an HTML language server to `.lt` files as
well, next to `luna lsp`, as templ's documentation does for its files:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]`
  in the `lua-template` language.
- Neovim: add `"luatemplate"` to the `filetypes` of your HTML server.
