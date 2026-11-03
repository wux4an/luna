---
title: Translate a program
order: 230
---

# Translate a program

[`@std.i18n`] translates the messages of a program. A message is written in English in the code, and a catalog gives its translation for each language. The translator picks the language that the environment gives it, and it uses the plural form that the language needs. This guide builds a translator with a Spanish catalog, and it shows what happens when a text is missing.

## Write a catalog

A catalog maps a language tag to a table. The keys of that table are the English texts, and the values are their translations. A value in `{name}` form is a placeholder that the code fills in:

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

The `locale` option sets the language. Without it, [`i18n.new`] uses the language of the environment, from `LC_ALL`, `LC_MESSAGES` or `LANG`. Set it in the tests so that their output does not change with the machine.

## Translate a message with a count

A message with a count needs a plural form, because languages count differently. A catalog entry for a plural is a table with the CLDR categories, such as `one` and `other`. `t.plural` picks the category of the number:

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

The categories follow the CLDR rules of each language. Russian, for example, has a separate `few` category for 3:

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Keep the source text when a translation is missing

A text that has no translation is shown in its English form. The program keeps running, and the missing text is simple to find: [`i18n.check`] lists the entries that are missing or unused. So a message is never shown blank.

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Choose the language of a program

Read the language from the settings of the program, or from the environment. Pass the list of languages, best first, and the translator uses the first one that has a catalog:

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## What can go wrong

- A translation with a placeholder that the English text does not have is shown as written. Use the same placeholders in every language.
- A plural form that the catalog does not have shows the source text, with the number filled in.
- A text built at run time, such as `"Hello, " .. name`, cannot be found by [`i18n.check`]. Write the whole message with a placeholder.

## See also

- [`@std.i18n`]: the locale and the plural rules of each language.
- [Render text and HTML](templates.md): templates that also use translated text.
