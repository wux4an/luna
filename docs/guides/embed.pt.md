---
title: Inclua arquivos dentro do binário
order: 100
---

# Inclua arquivos dentro do binário

[`@std.embed`] coloca arquivos dentro de um binário. Um programa que `luna build` gera pode ler um schema, um template ou uma página web de dentro de si mesmo, então o binário roda sem nenhum outro arquivo ao lado. Este guia embute um arquivo e um conjunto de arquivos, e os lê.

Os exemplos abaixo precisam de arquivos ao lado do script. Os seus blocos não rodam nos testes, então são mostrados como foram escritos.

## Embuta um arquivo

[`embed.file`] declara um arquivo e retorna o seu conteúdo. Dê a ele um caminho literal, uma string escrita no código, para que `luna build` encontre o arquivo. Com `schema.sql` ao lado do script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Sob `luna run`, o arquivo é lido do disco quando a chamada roda. Em um binário, o arquivo está dentro do programa, e o disco não é lido.

## Embuta um conjunto de arquivos

[`embed.files`] declara todos os arquivos que casam com os seus padrões. Ele retorna um sistema de arquivos somente leitura com as funções `read`, `list`, `exists` e `size`. Os padrões usam as regras de [`pattern.match`]. Com os arquivos `static/index.html` e `static/style.css` ao lado do script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Gere um binário com os arquivos

`luna build` encontra as chamadas de `embed.file` e `embed.files` no programa, e lê os arquivos no momento da compilação. Um binário gerado assim roda em qualquer lugar, mesmo depois que o diretório é removido:

```sh
luna build app.lua -o app
```

Os argumentos de `embed` precisam ser strings literais. Um caminho montado em tempo de execução, como `embed.file(dir .. "/x.sql")`, não é encontrado por `luna build`, e o binário falha quando a chamada roda.

## O que pode dar errado

- Um padrão sem arquivo correspondente é um erro. `luna build` o informa, e sob `luna run` a chamada levanta um erro.
- O lint `embed-unresolved` (`L1052`) aponta uma chamada que `luna build` não consegue resolver, como um caminho que não é literal. Um lint de correção interrompe a compilação até você corrigir a chamada.
- Um arquivo que muda depois da compilação não está no binário. Compile de novo para embutir o texto alterado.

## Veja também

- [Deixe um binário menor](size.md): o que cada arquivo acrescenta ao binário.
- [Leia, escreva e observe arquivos](files.md): ler arquivos em tempo de execução, a partir do disco.
