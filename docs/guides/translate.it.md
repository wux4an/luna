---
title: Tradurre un programma
order: 230
---

# Tradurre un programma

[`@std.i18n`] traduce i messaggi di un programma. Un messaggio è scritto in inglese nel codice, e un catalogo ne dà la traduzione per ogni lingua. Il traduttore sceglie la lingua che gli dà l'ambiente, e usa la forma del plurale che la lingua richiede. Questa guida costruisce un traduttore con un catalogo spagnolo, e mostra cosa succede quando un testo manca.

## Scrivere un catalogo

Un catalogo associa un tag di lingua a una tabella. Le chiavi di quella tabella sono i testi inglesi, e i valori sono le loro traduzioni. Un valore in forma `{name}` è un segnaposto che il codice riempie:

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

L'opzione `locale` imposta la lingua. Senza di essa, [`i18n.new`] usa la lingua dell'ambiente, da `LC_ALL`, `LC_MESSAGES` o `LANG`. Impostala nei test, così il loro output non cambia con la macchina.

## Tradurre un messaggio con un conteggio

Un messaggio con un conteggio richiede una forma del plurale, perché le lingue contano in modo diverso. Una voce del catalogo per un plurale è una tabella con le categorie CLDR, come `one` e `other`. `t.plural` sceglie la categoria del numero:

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

Le categorie seguono le regole CLDR di ogni lingua. Il russo, per esempio, ha una categoria `few` separata per 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Mantenere il testo originale quando manca una traduzione

Un testo senza traduzione viene mostrato nella sua forma inglese. Il programma continua a girare, e il testo mancante è facile da trovare: [`i18n.check`] elenca le voci mancanti o non usate. Così un messaggio non appare mai vuoto.

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Scegliere la lingua di un programma

Leggi la lingua dalle impostazioni del programma, o dall'ambiente. Passa la lista delle lingue, la migliore per prima, e il traduttore usa la prima che ha un catalogo:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## Cosa può andare storto

- Una traduzione con un segnaposto che il testo inglese non ha viene mostrata così com'è. Usa gli stessi segnaposti in ogni lingua.
- Una forma del plurale che il catalogo non ha mostra il testo originale, con il numero già inserito.
- Un testo costruito a runtime, come `"Hello, " .. name`, non può essere trovato da [`i18n.check`]. Scrivi l'intero messaggio con un segnaposto.

## Vedi anche

- [`@std.i18n`]: la lingua e le regole dei plurali di ogni lingua.
- [Generare testo e HTML](templates.md): template che usano anche testo tradotto.
