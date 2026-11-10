---
title: Configure seu editor
order: 40
---

# Configure seu editor

`luna lsp` é um servidor de linguagem. Um editor que fala o Language Server Protocol o inicia com o comando `luna lsp`, e então o editor recebe os diagnósticos, a formatação e o autocompletar do luna. O editor não precisa de nenhuma outra configuração. O luna lê o resto do `Luna.toml` do projeto, e não grava nada dentro do projeto.

Ao final, seu editor mostra os diagnósticos do luna enquanto você digita. As seções abaixo cobrem Helix, Neovim e VS Code.

## O que o seu editor recebe

- **Diagnósticos enquanto você digita.** Eles têm os códigos e níveis do `luna lint`. Defina os níveis em `[lint]` do `Luna.toml`.
- **Formatação** com `luna fmt`, usando a seção `[fmt]` do `Luna.toml`. As opções de indentação do próprio editor não se aplicam.
- **Correções rápidas.** Cada correção do `luna lint --fix` vira uma, assim como as ações que o LuaLS oferece.
- **Autocompletar, hover, ir para a definição, referências, renomear, ajuda de assinatura e inlay hints.** Vêm do LuaLS, em todos os arquivos do projeto e em [`@std`](../std/index.md).
- **Templates** em arquivos `.lt`, escritos com [`@std.template`]. O Lua dentro das tags `<% %>` funciona nas linhas e colunas do próprio template. Entradas tipadas (`---@param`) e auxiliares (`---@helper`) também funcionam. Uma tag deixada aberta é um erro imediato.
- **Mudanças no `Luna.toml` valem na hora,** sem reiniciar o servidor.

A raiz de um projeto é o diretório que contém o `Luna.toml`, ou o diretório que o editor abre.

## Helix

Adicione a linguagem e o servidor em `~/.config/helix/languages.toml`:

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

Os arquivos de template usam a mesma sintaxe de ERB e EJS (`<% %>`, `<%= %>`, `<%- %>`, `<%# %>` e `-%>`). A gramática tree-sitter `embedded-template` do Helix os analisa. Para o destaque de sintaxe, a linguagem de template reaproveita as consultas do EJS para as tags, e injeta HTML e Lua. Crie `~/.config/helix/runtime/queries/lua-template/highlights.scm`:

```query
; inherits: ejs
```

Depois crie `~/.config/helix/runtime/queries/lua-template/injections.scm`:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Rode `hx --health lua-template`. Ele deve listar `luna` e as consultas de destaque.

## Neovim (0.11 ou mais recente)

Coloque isto na sua configuração. Ele registra o tipo de arquivo de template, inicia `luna lsp` para arquivos Lua e de template, e formata cada buffer Lua com `luna fmt` quando você salva:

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

O Neovim procura as consultas pela linguagem, não pelo tipo de arquivo. Então as injeções vão em `~/.config/nvim/queries/embedded_template/injections.scm`. Este arquivo substitui o que o nvim-treesitter traz, então arquivos ERB também recebem Lua injetado. As consultas ainda não foram testadas no Neovim. São as do Helix:

```query
((content) @injection.content
 (#set! injection.language "html")
 (#set! injection.combined))

((code) @injection.content
 (#set! injection.language "lua")
 (#set! injection.combined))
```

Se o `lua_ls` também estiver ativo, desative-o nos projetos do luna. Os dois servidores relatariam cada problema duas vezes.

## VS Code

O luna não publica uma extensão. Qualquer extensão que inicie um servidor de linguagem a partir de um comando funciona. Dê a ela `luna lsp` como comando para a linguagem `lua` e para arquivos `*.lt`. Associe `*.lt` a uma linguagem própria, ou a `html` para o destaque de sintaxe.

Desligue o servidor próprio da extensão Lua (a configuração `Lua.enable`) nos projetos do luna. Caso contrário, os dois servidores relatam cada problema.

## HTML em templates

O `luna lsp` conhece o Lua dentro de um template, mas não o seu HTML. Uma requisição fora das tags não recebe resposta. Para o HTML, associe um servidor de linguagem HTML aos arquivos `.lt`, ao lado do `luna lsp`:

- Helix: `language-servers = ["luna-lsp", "vscode-html-language-server"]` na linguagem `lua-template`.
- Neovim: adicione `"luatemplate"` aos `filetypes` do seu servidor HTML.

Próximo: [O que vem depois](next.md).
