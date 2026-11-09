---
title: Traduire un programme
order: 230
---

# Traduire un programme

[`@std.i18n`] traduit les messages d'un programme. Un message est écrit en anglais dans le code, et un catalogue donne sa traduction pour chaque langue. Le traducteur choisit la langue que l'environnement lui donne, et il utilise la forme du pluriel que la langue demande. Ce guide construit un traducteur avec un catalogue espagnol, et montre ce qui se passe quand un texte manque.

## Écrire un catalogue

Un catalogue associe une étiquette de langue à une table. Les clés de cette table sont les textes anglais, et les valeurs sont leurs traductions. Une valeur de la forme `{name}` est un emplacement que le code remplit :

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

L'option `locale` définit la langue. Sans elle, [`i18n.new`] utilise la langue de l'environnement, à partir de `LC_ALL`, `LC_MESSAGES` ou `LANG`. Définissez-la dans les tests pour que leur sortie ne change pas selon la machine.

## Traduire un message avec un compte

Un message avec un compte a besoin d'une forme de pluriel, parce que les langues ne comptent pas de la même façon. Une entrée de catalogue pour un pluriel est une table avec les catégories CLDR, comme `one` et `other`. `t.plural` choisit la catégorie du nombre :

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

Les catégories suivent les règles CLDR de chaque langue. Le russe, par exemple, a une catégorie `few` séparée pour 3 :

```lua
local i18n = require("@std.i18n")

i18n.plural("ru", 1) --> "one"
i18n.plural("ru", 3) --> "few"
i18n.plural("ru", 5) --> "many"
```

## Garder le texte source quand une traduction manque

Un texte sans traduction s'affiche sous sa forme anglaise. Le programme continue de tourner, et le texte manquant est facile à trouver : [`i18n.check`] liste les entrées manquantes ou inutilisées. Ainsi, un message n'apparaît jamais vide.

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = {} }, { locale = { "es" } })
t("Goodbye") --> "Goodbye"
```

## Choisir la langue d'un programme

Lisez la langue dans les réglages du programme, ou dans l'environnement. Passez la liste des langues, de la préférée à la moins préférée, et le traducteur utilise la première qui a un catalogue :

```lua
local i18n = require("@std.i18n")

local t = i18n.new({ es = { ["Yes"] = "Sí" }, fr = { ["Yes"] = "Oui" } }, {
  locale = { "pt-BR", "fr", "es" },
})
t("Yes") --> "Oui"
```

## Ce qui peut mal tourner

- Une traduction avec un emplacement que le texte anglais n'a pas s'affiche telle quelle. Utilisez les mêmes emplacements dans chaque langue.
- Une forme de pluriel que le catalogue n'a pas affiche le texte source, avec le nombre rempli.
- Un texte construit à l'exécution, comme `"Hello, " .. name`, ne peut pas être trouvé par [`i18n.check`]. Écrivez le message entier avec un emplacement.

## Voir aussi

- [`@std.i18n`] : la langue et les règles de pluriel de chaque langue.
- [Afficher du texte et du HTML](templates.md) : des gabarits qui utilisent aussi du texte traduit.
