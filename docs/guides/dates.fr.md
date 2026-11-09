---
title: Travailler avec les dates et les fuseaux horaires
order: 210
---

# Travailler avec les dates et les fuseaux horaires

[`@std.datetime`] analyse, formate et convertit les dates et les heures, avec les fuseaux horaires de la base IANA que luna inclut. [`@std.time`] donne l'heure actuelle et les durées d'un programme. Une date-heure qui a un fuseau garde son fuseau : une conversion vers un autre fuseau donne donc le même instant, dans ce fuseau.

## Analyser une date et une heure

[`datetime.parse`] lit le texte ISO 8601 et RFC 3339. Un texte sans décalage est une date-heure locale. Passez `zone` pour indiquer le fuseau de ce texte :

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

Le décalage `-04:00` est celui de l'heure d'été de New York à cette date. Luna le choisit d'après le fuseau, et non d'après le texte.

## Convertir vers un autre fuseau

`value:to_zone` renvoie le même instant dans un autre fuseau. Le résultat de `value:format` montre le décalage de ce fuseau :

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formater avec un format

`value:format` prend un format, c'est-à-dire une chaîne de directives `strftime` comme `%Y`, `%m` et `%d` :

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Pour lire une date selon un format, passez ce format à [`datetime.parse`] dans `layout` :

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Ajouter et comparer

`value:add` décale une date de années, mois, semaines, jours, heures, minutes ou secondes. `value:diff` donne la différence entre deux valeurs :

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Quand le jour n'existe pas dans le mois cible, le résultat est le dernier jour de ce mois. Ajouter un mois au 31 janvier 2026 donne le 28 février 2026.

## Lire un horodatage Unix

[`datetime.from_timestamp`] transforme les secondes écoulées depuis 1970 en valeur dans un fuseau, et `value:timestamp` reconvertit une valeur en secondes :

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Écrire des durées

[`time.format_duration`] écrit un nombre de secondes sous forme de texte, et [`time.parse_duration`] relit ce texte :

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Obtenir l'heure actuelle

[`time.now`] renvoie l'heure actuelle en secondes depuis 1970, avec une fraction. [`datetime.now`] renvoie la date-heure actuelle dans un fuseau. Les deux changent à chaque appel : les tests les vérifient donc dans un intervalle, et non sur une valeur précise :

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## Ce qui peut mal tourner

- `nil`, un message et le code `invalid` : le texte n'est pas une date ou une heure dans les formes que [`datetime.parse`] accepte. Utilisez `layout` pour les autres formes.
- Un nom de fuseau inconnu donne une erreur. Vérifiez l'orthographe dans [`datetime.zones`].
- Une heure locale qui n'existe pas, comme 02:30 le 2026-03-08 à New York, avance jusqu'à 03:30, avec le décalage `-04:00`. Donnez un fuseau et vérifiez le résultat au moment des changements d'heure.

## Voir aussi

- [Lire les fichiers de configuration](settings.md) : les dates dans les fichiers TOML et YAML.
- [`@std.time`] : l'horloge et les durées d'un programme.
