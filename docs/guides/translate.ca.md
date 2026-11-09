---
title: Tradueix un programa
order: 230
---

# Tradueix un programa

[`@std.i18n`] tradueix els missatges d'un programa. Un missatge s'escriu en anglès al codi, i un catàleg en dona la traducció per a cada idioma. El traductor tria l'idioma que li dona l'entorn, i fa servir la forma plural que necessita l'idioma. Aquesta guia construeix un traductor amb un catàleg en espanyol, i mostra què passa quan falta un text.

## Escriu un catàleg

Un catàleg associa una etiqueta d'idioma amb una taula. Les claus d'aquesta taula són els textos en anglès, i els valors són les seves traduccions. Un valor en forma `{name}` és un marcador que omple el codi:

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

L'opció `locale` fixa l'idioma. Sense ella, [`i18n.new`] fa servir l'idioma de l'entorn, de `LC_ALL`, `LC_MESSAGES` o `LANG`. Fixa-la a les proves perquè la seva sortida no canviï amb la màquina.

## Tradueix un missatge amb un recompte

Un missatge amb un recompte necessita una forma plural, perquè els idiomes compten de manera diferent. Una entrada de catàleg per a un plural és una taula amb les categories CLDR, com `one` i `other`. `t.plural` tria la categoria del número:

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

Les categories segueixen les regles CLDR de cada idioma. El rus, per exemple, té una categoria `few` separada per al 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Mantén el text original quan falta una traducció

Un text que no té traducció es mostra en la seva forma anglesa. El programa continua funcionant, i el text que falta és fàcil de trobar: [`i18n.check`] enumera les entrades que falten o no s'usen. Així, un missatge mai no es mostra en blanc:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Escull l'idioma d'un programa

Llegeix l'idioma de la configuració del programa, o de l'entorn. Passa la llista d'idiomes, el millor primer, i el traductor fa servir el primer que tingui un catàleg:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## Què pot sortir malament

- Una traducció amb un marcador que el text anglès no té es mostra tal com està escrita. Fes servir els mateixos marcadors en tots els idiomes.
- Una forma plural que el catàleg no té mostra el text original, amb el número omplert.
- Un text construït en temps d'execució, com `"Hello, " .. name`, no el pot trobar [`i18n.check`]. Escriu el missatge sencer amb un marcador.

## Vegeu també

- [`@std.i18n`]: la configuració regional i les regles de plural de cada idioma.
- [Renderitza text i HTML](templates.md): plantilles que també fan servir text traduït.
