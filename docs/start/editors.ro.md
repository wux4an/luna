---
title: Configurează editorul
order: 40
---

# Configurează editorul

`luna lsp` este un server de limbaj. Un editor care vorbește Language Server Protocol îl pornește cu comanda `luna lsp`, iar apoi editorul primește diagnosticele, formatarea și completarea de la luna. Editorul nu are nevoie de altă setare. Luna citește restul din `Luna.toml` al proiectului și nu scrie nimic în proiect.

Până la final, editorul tău arată diagnosticele luna pe măsură ce scrii. Secțiunile de mai jos acoperă Helix, Neovim și VS Code.

## Ce primește editorul tău

- **Diagnostice pe măsură ce scrii.** Au codurile și nivelurile lui `luna lint`. Setează nivelurile în `[lint]` din `Luna.toml`.
- **Formatare** cu `luna fmt`, folosind secțiunea `[fmt]` din `Luna.toml`. Opțiunile de indentare ale editorului nu se aplică.
- **Corecturi rapide.** Fiecare corectură din `luna lint --fix` este una, la fel și acțiunile pe care le oferă LuaLS.
- **Completare, hover, mergi la definiție, referințe, redenumire, ajutor de semnătură și indicii inline.** Vin de la LuaLS, pe toate fișierele proiectului și din [`@std`](../std/index.md).
- **Șabloane** în fișiere `.lt`, scrise cu [`@std.template`]. Lua din etichetele `<% %>` funcționează la liniile și coloanele proprii ale șablonului. Intrările tipizate (`---@param`) și ajutoarele (`---@helper`) funcționează și ele. O etichetă lăsată deschisă este o eroare imediat.
- **Modificările din `Luna.toml` se aplică imediat,** fără o repornire a serverului.

Rădăcina unui proiect este directorul care conține `Luna.toml`, sau directorul pe care îl deschide editorul.

## Helix

Adaugă limbajul și serverul în `~/.config/helix/languages.toml`:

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

Fișierele șablon folosesc aceeași sintaxă ca ERB și EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` și `-%>`). Gramatica tree-sitter `embedded-template` a lui Helix le analizează. Pentru evidențiere, limbajul șablonului refolosește interogările EJS pentru etichete și injectează HTML și Lua. Creează `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Apoi creează `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Rulează `hx --health lua-template`. Ar trebui să listeze `luna` și interogările de evidențiere.

## Neovim (0.11 sau mai nou)

Pune asta în configurația ta. Înregistrează tipul de fișier șablon, pornește `luna lsp` pentru fișierele Lua și șablon și formatează fiecare buffer Lua cu `luna fmt` când salvezi:

```lua no-run
# local vim ---@type any
vim.filetype.add({ extension = { lt = "luatemplate" } })
-- Evidențierea: embedded_template din tree-sitter (`:TSInstall embedded_template html lua`)
-- și injecțiile de mai jos.
vim.treesitter.language.register("embedded_template", "luatemplate")

vim.lsp.config("luna", {
  cmd = { "luna", "lsp" },
  filetypes = { "lua", "luatemplate" },
  root_markers = { "Luna.toml", ".git" },
})
vim.lsp.enable("luna")

-- Formatează la salvare cu luna fmt (prin server).
vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.lua",
  callback = function() vim.lsp.buf.format({ name = "luna" }) end,
})
```

Neovim caută interogările după limbaj, nu după tipul fișierului. Deci injecțiile merg în `~/.config/nvim/queries/embedded_template/injections.scm`. Acest fișier înlocuiește pe cel pe care îl livrează nvim-treesitter, deci și fișierele ERB primesc Lua injectat. Interogările nu sunt încă testate în Neovim. Sunt cele din Helix:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Dacă `lua_ls` este și el activat, dezactivează-l în proiectele luna. Ambele servere ar raporta fiecare problemă de două ori.

## VS Code

luna nu publică o extensie. Orice extensie care pornește un server de limbaj dintr-o comandă funcționează. Dă-i `luna lsp` ca și comandă pentru limbajul `lua` și pentru fișierele `*.lt`. Asociază `*.lt` cu un limbaj al lui, sau cu `html` pentru evidențiere.

Oprește serverul propriu al extensiei Lua (setarea lui `Lua.enable`) în proiectele luna. Altfel, ambele servere raportează fiecare problemă.

## HTML în șabloane

`luna lsp` cunoaște Lua dintr-un șablon, dar nu și HTML-ul lui. O cerere în afara etichetelor nu primește răspuns. Pentru HTML, atașează un server de limbaj HTML la fișierele `.lt`, alături de `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` în limbajul `lua-template`.
- Neovim: adaugă `"luatemplate"` la `filetypes` serverului tău HTML.

Urmează: [Ce urmează](next.md).
