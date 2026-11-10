---
title: Configurar l'editor
order: 40
---

# Configurar l'editor

`luna lsp` és un servidor de llenguatge. Un editor que parla el Language Server Protocol l'inicia amb la comanda `luna lsp`, i després l'editor rep els diagnòstics, el formatat i el completat de luna. L'editor no necessita cap altra configuració. Luna llegeix la resta del `Luna.toml` del projecte, i no escriu res dins del projecte.

Al final, el vostre editor mostra els diagnòstics de luna mentre escriviu. Les seccions següents cobreixen Helix, Neovim i VS Code.

## Què rep el vostre editor

- **Diagnòstics mentre escriviu.** Tenen els codis i els nivells de `luna lint`. Definiu els nivells a `[lint]` de `Luna.toml`.
- **Formatat** amb `luna fmt`, fent servir la secció `[fmt]` de `Luna.toml`. Les opcions d'indentació pròpies de l'editor no s'apliquen.
- **Correccions ràpides.** Cada correcció de `luna lint --fix` n'és una, i també ho són les accions que ofereix LuaLS.
- **Completat, informació en passar el ratolí, anar a la definició, referències, reanomenar, ajuda de signatura i suggeriments en línia.** Vénen de LuaLS, per tots els fitxers del projecte i de [`@std`](../std/index.md).
- **Plantilles** en fitxers `.lt`, escrites amb [`@std.template`]. El Lua dins de les etiquetes `<% %>` funciona a les línies i columnes pròpies de la plantilla. Les entrades tipades (`---@param`) i els ajudants (`---@helper`) també funcionen. Una etiqueta que queda oberta és un error de seguida.
- **Els canvis a `Luna.toml` s'apliquen de seguida,** sense reiniciar el servidor.

L'arrel d'un projecte és el directori que conté `Luna.toml`, o el directori que obre l'editor.

## Helix

Afegiu el llenguatge i el servidor a `~/.config/helix/languages.toml`:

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

Els fitxers de plantilla fan servir la mateixa sintaxi que ERB i EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` i `-%>`). La gramàtica tree-sitter `embedded-template` de Helix els analitza. Per al ressaltat, el llenguatge de plantilla reutilitza les consultes d'EJS per a les etiquetes, i injecta HTML i Lua. Creeu `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Després creeu `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Executeu `hx --health lua-template`. Hauria de llistar `luna` i les consultes de ressaltat.

## Neovim (0.11 o posterior)

Poseu això a la vostra configuració. Registra el tipus de fitxer de plantilla, inicia `luna lsp` per als fitxers Lua i de plantilla, i formata cada buffer Lua amb `luna fmt` en desar-lo:

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Ressaltat: embedded_template de tree-sitter (`:TSInstall embedded_template html lua`)
-- i les injeccions de més avall.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Formata en desar amb luna fmt (a través del servidor).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim busca les consultes per llenguatge, no per tipus de fitxer. Així que les injeccions van a `~/.config/nvim/queries/embedded_template/injections.scm`. Aquest fitxer reemplaça el que distribueix nvim-treesitter, de manera que els fitxers ERB també reben Lua injectat. Les consultes encara no s'han provat a Neovim. Són les de Helix:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Si també teniu `lua_ls` activat, desactiveu-lo als projectes de luna. Els dos servidors informarien de cada problema dues vegades.

## VS Code

luna no publica cap extensió. Qualsevol extensió que iniciï un servidor de llenguatge des d'una comanda funciona. Doneu-li `luna lsp` com a comanda per al llenguatge `lua` i per als fitxers `*.lt`. Associeu `*.lt` amb un llenguatge propi, o amb `html` per al ressaltat.

Desactiveu el servidor propi de l'extensió de Lua (la seva opció `Lua.enable`) als projectes de luna. Si no, els dos servidors informarien de cada problema.

## HTML a les plantilles

`luna lsp` coneix el Lua dins d'una plantilla, però no el seu HTML. Una petició fora de les etiquetes no rep resposta. Per a l'HTML, associeu un servidor de llenguatge HTML als fitxers `.lt` a més de `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` al llenguatge `lua-template`.
- Neovim: afegiu `"luatemplate"` als `filetypes` del vostre servidor HTML.

Següent: [Què cal fer després](next.md).
