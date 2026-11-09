---
title: Renderizar texto e HTML
order: 240
---

# Renderizar texto e HTML

[`@std.template`] preenche um texto com dados. Um template é uma string com tags `<% %>` que contêm código Lua. Sua tag de saída, `<%= %>`, escapa o valor para HTML, então o texto de um usuário não consegue acrescentar uma tag à página. [`@std.html`] analisa e escapa HTML nos casos que um template não cobre.

## Preencher um template com dados

[`template.render`] compila um template e o preenche com uma tabela de dados. Uma tag `<%= %>` escreve o valor da sua expressão:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Escapar valores para HTML

`<%= %>` escapa os caracteres `&`, `<`, `>`, `"` e `'`. Um valor que contém marcação é escrito como texto, não como tag:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Use `<%- %>` apenas para um valor que você mesmo verificou. Ele escreve o valor sem escapar.

## Repetir uma parte de um template

O código dentro de `<% %>` roda no template. Um laço repete o texto entre as suas tags:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compilar um template uma vez

Um programa que renderiza o mesmo template muitas vezes o compila uma única vez. [`template.compile`] retorna uma função que recebe os dados e retorna o texto:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Ler um template de um arquivo

[`template.compile_file`] lê um template com [`@std.fs`]. Um template pode referenciar outro template com `include`, e os nomes são relativos ao arquivo. Mantenha os templates em um diretório, e embuta-os com [`@std.embed`] quando o programa for distribuído como binário.

## Analisar HTML

[`html.parse`] lê um documento HTML e nunca falha: ele corrige as tags que não são fechadas na ordem certa, como um navegador faz. [`html.escape`] escapa texto para uma página HTML, e [`html.unescape`] transforma as entidades do HTML de volta em caracteres:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## O que pode dar errado

- Um template com uma tag que não é fechada resulta em `nil`, uma mensagem e um código. Leia a mensagem: ela indica a linha do template.
- Uma tag `<%- %>` com texto de usuário permite que esse texto escreva marcação na página. Use `<%= %>` para texto de usuário.
- Um valor que o template não tem é `nil`, e `<%= %>` escreve uma string vazia para ele. Confira os dados antes de renderizar.

## Veja também

- [Traduzir um programa](translate.md): texto traduzido em templates.
- [Servir HTTP](server.md): enviar a página renderizada como resposta de uma rota.
