---
title: Configura il tuo editor
order: 40
---

# Configura il tuo editor

`luna lsp` è un language server. Un editor che parla il Language Server Protocol lo avvia con il comando `luna lsp`, e poi l'editor riceve i diagnostici, la formattazione e il completamento di luna. L'editor non ha bisogno di altre impostazioni. Luna legge il resto dal `Luna.toml` del progetto, e non scrive nulla nel progetto.

Alla fine, il tuo editor mostra i diagnostici di luna mentre scrivi. Le sezioni qui sotto trattano Helix, Neovim e VS Code.

## Che cosa riceve il tuo editor

- **Diagnostici mentre scrivi.** Hanno i codici e i livelli di `luna lint`. Imposta i livelli in `[lint]` di `Luna.toml`.
- **Formattazione** con `luna fmt`, usando la sezione `[fmt]` di `Luna.toml`. Le opzioni di indentazione dell'editor non si applicano.
- **Correzioni rapide.** Ogni correzione di `luna lint --fix` lo è, e lo sono anche le azioni che offre LuaLS.
- **Completamento, hover, vai alla definizione, riferimenti, rinomina, aiuto sulla firma e suggerimenti inline.** Arrivano da LuaLS, su tutti i file del progetto e su [`@std`](../std/index.md).
- **Template** nei file `.lt`, scritti con [`@std.template`]. Il Lua dentro i tag `<% %>` funziona sulle righe e sulle colonne del template stesso. Anche gli input tipizzati (`---@param`) e gli helper (`---@helper`) funzionano. Un tag lasciato aperto è subito un errore.
- **Le modifiche a `Luna.toml` si applicano subito,** senza riavviare il server.

La radice di un progetto è la directory che contiene `Luna.toml`, oppure la directory che apre l'editor.

## Helix

Aggiungi il linguaggio e il server a `~/.config/helix/languages.toml`:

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

I file di template usano la stessa sintassi di ERB ed EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` e `-%>`). La grammatica tree-sitter `embedded-template` di Helix li analizza. Per l'evidenziazione, il linguaggio dei template riusa le query di EJS per i tag, e inietta HTML e Lua. Crea `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Poi crea `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Esegui `hx --health lua-template`. Dovrebbe elencare `luna` e le query di evidenziazione.

## Neovim (0.11 o successivo)

Metti questo nella tua configurazione. Registra il tipo di file dei template, avvia `luna lsp` per i file Lua e di template, e formatta ogni buffer Lua con `luna fmt` quando lo salvi:

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Evidenziazione: embedded_template di tree-sitter (`:TSInstall embedded_template html lua`)
-- e le iniezioni qui sotto.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Formatta al salvataggio con luna fmt (tramite il server).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim cerca le query per linguaggio, non per tipo di file. Quindi le injection vanno in `~/.config/nvim/queries/embedded_template/injections.scm`. Questo file sostituisce quello che fornisce nvim-treesitter, quindi anche i file ERB ricevono Lua iniettato. Le query non sono ancora state provate in Neovim. Sono quelle di Helix:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Se anche `lua_ls` è attivo, disattivalo nei progetti di luna. Entrambi i server segnalerebbero ogni problema due volte.

## VS Code

luna non pubblica un'estensione. Funziona qualsiasi estensione che avvia un language server da un comando. Dai `luna lsp` come comando per il linguaggio `lua` e per i file `*.lt`. Associa `*.lt` a un linguaggio proprio, oppure a `html` per l'evidenziazione.

Disattiva il server proprio dell'estensione Lua (la sua impostazione `Lua.enable`) nei progetti di luna. Altrimenti entrambi i server segnalerebbero ogni problema.

## HTML nei template

`luna lsp` conosce il Lua dentro un template, ma non il suo HTML. Una richiesta fuori dai tag non ottiene risposta. Per l'HTML, collega un language server HTML ai file `.lt`, accanto a `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` nel linguaggio `lua-template`.
- Neovim: aggiungi `"luatemplate"` ai `filetypes` del tuo server HTML.

Avanti: [Cosa fare dopo](next.md).
