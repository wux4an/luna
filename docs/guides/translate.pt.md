---
title: Traduzir um programa
order: 230
---

# Traduzir um programa

[`@std.i18n`] traduz as mensagens de um programa. Uma mensagem é escrita em inglês no código, e um catálogo dá a sua tradução para cada idioma. O tradutor escolhe o idioma que o ambiente informa, e usa a forma plural que o idioma exige. Este guia constrói um tradutor com um catálogo em espanhol, e mostra o que acontece quando um texto está faltando.

## Escrever um catálogo

Um catálogo associa uma etiqueta de idioma a uma tabela. As chaves dessa tabela são os textos em inglês, e os valores são as suas traduções. Um valor na forma `{name}` é um marcador que o código preenche:

```lua
local i18n = require("@std.i18n")

local catalogs = {
  es = {
    ["Hello, {name}!"] = "¡Hola, {name}!",
  },
}

local t = i18n.new(catalogs, { locale = { "es" } })
t("Hello, {name}!", { name = "Ana" }) --> "¡Hola, Ana!"
```

A opção `locale` define o idioma. Sem ela, [`i18n.new`] usa o idioma do ambiente, de `LC_ALL`, `LC_MESSAGES` ou `LANG`. Defina-a nos testes para que a saída não mude de acordo com a máquina.

## Traduzir uma mensagem com contagem

Uma mensagem com contagem precisa de uma forma plural, porque os idiomas contam de jeitos diferentes. Uma entrada de catálogo para plural é uma tabela com as categorias do CLDR, como `one` e `other`. `t.plural` escolhe a categoria do número:

```lua
local i18n = require("@std.i18n")

local catalogs = {
  es = {
    ["{n} file"] = { one = "{n} archivo", other = "{n} archivos" },
  },
}

local t = i18n.new(catalogs, { locale = { "es" } })
t.plural("{n} file", "{n} files", 1, { n = 1 }) --> "1 archivo"
t.plural("{n} file", "{n} files", 3, { n = 3 }) --> "3 archivos"
```

As categorias seguem as regras do CLDR de cada idioma. O russo, por exemplo, tem uma categoria `few` separada para o 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Manter o texto original quando falta uma tradução

Um texto sem tradução é mostrado na sua forma em inglês. O programa continua rodando, e o texto faltante é fácil de achar: [`i18n.check`] lista as entradas que faltam ou não são usadas. Assim, uma mensagem nunca aparece em branco:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Escolher o idioma de um programa

Leia o idioma das configurações do programa, ou do ambiente. Passe a lista de idiomas, do preferido para o menos preferido, e o tradutor usa o primeiro que tiver um catálogo:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## O que pode dar errado

- Uma tradução com um marcador que o texto em inglês não tem é mostrada como está escrita. Use os mesmos marcadores em todos os idiomas.
- Uma forma plural que o catálogo não tem mostra o texto original, com o número preenchido.
- Um texto montado em tempo de execução, como `"Hello, " .. name`, não pode ser encontrado por [`i18n.check`]. Escreva a mensagem inteira com um marcador.

## Veja também

- [`@std.i18n`]: o idioma e as regras de plural de cada idioma.
- [Renderizar texto e HTML](templates.md): templates que também usam texto traduzido.
