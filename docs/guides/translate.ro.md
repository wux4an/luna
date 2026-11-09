---
title: Traduce un program
order: 230
---

# Traduce un program

[`@std.i18n`] traduce mesajele unui program. Un mesaj este scris în engleză în cod, iar un catalog îi dă traducerea pentru fiecare limbă. Traducătorul alege limba pe care i-o dă mediul și folosește forma de plural pe care o cere limba. Acest ghid construiește un traducător cu un catalog în spaniolă și arată ce se întâmplă când un text lipsește.

## Scrie un catalog

Un catalog asociază o etichetă de limbă cu un tabel. Cheile acelui tabel sunt textele în engleză, iar valorile sunt traducerile lor. O valoare în forma `{name}` este un substituent pe care îl completează codul:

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

Opțiunea `locale` setează limba. Fără ea, [`i18n.new`] folosește limba mediului, din `LC_ALL`, `LC_MESSAGES` sau `LANG`. Setează-o în teste, ca ieșirea lor să nu depindă de mașină.

## Traduce un mesaj cu un număr

Un mesaj cu un număr are nevoie de o formă de plural, pentru că limbile numără diferit. O intrare de plural din catalog este un tabel cu categoriile CLDR, cum ar fi `one` și `other`. `t.plural` alege categoria numărului:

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

Categoriile urmează regulile CLDR ale fiecărei limbi. Rusa, de exemplu, are o categorie `few` separată pentru 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Păstrează textul sursă când lipsește o traducere

Un text care nu are traducere se afișează în forma sa engleză. Programul continuă să ruleze, iar textul lipsă este ușor de găsit: [`i18n.check`] listează intrările care lipsesc sau nu sunt folosite. Așa, un mesaj nu apare niciodată gol:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Alege limba unui program

Citește limba din setările programului sau din mediu. Dă lista limbilor, cea mai bună primul, iar traducătorul folosește prima care are un catalog:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## Ce poate merge greșit

- O traducere cu un substituent pe care textul în engleză nu îl are este afișată așa cum este scrisă. Folosește aceiași substituenți în fiecare limbă.
- O formă de plural pe care catalogul nu o are afișează textul sursă, cu numărul completat.
- Un text construit la rulare, cum ar fi `"Hello, " .. name`, nu poate fi găsit de [`i18n.check`]. Scrie tot mesajul cu un substituent.

## Vezi și

- [`@std.i18n`]: limba și regulile de plural ale fiecărei limbi.
- [Randează text și HTML](templates.md): șabloane care folosesc și text tradus.
