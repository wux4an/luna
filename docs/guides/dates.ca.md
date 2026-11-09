---
title: Treballa amb dates i zones horàries
order: 210
---

# Treballa amb dates i zones horàries

[`@std.datetime`] analitza, formata i converteix dates i hores, amb les zones horàries de la base de dades IANA que inclou luna. [`@std.time`] dona l'hora actual i les durades d'un programa. Una data-hora que té una zona conserva la seva zona, així que una conversió a una altra zona dona el mateix instant en aquesta zona.

## Analitza una data i una hora

[`datetime.parse`] llegeix text ISO 8601 i RFC 3339. El text sense desplaçament és una data-hora local. Passa `zone` per indicar en quina zona està:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

El desplaçament `-04:00` és el de l'horari d'estiu de Nova York en aquella data. Luna el tria a partir de la zona, no del text.

## Converteix a una altra zona

`value:to_zone` retorna el mateix instant en una altra zona. El resultat de `value:format` mostra el desplaçament d'aquella zona:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formata amb un patró

`value:format` rep un patró, que és una cadena de directives de `strftime` com `%Y`, `%m` i `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Per llegir una data amb un patró, passa el patró a [`datetime.parse`] com a `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Suma i compara

`value:add` mou una data per anys, mesos, setmanes, dies, hores, minuts o segons. `value:diff` dona la diferència entre dos valors:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Quan el dia no existeix en el mes de destí, el resultat és l'últim dia d'aquell mes. Sumar un mes al 31 de gener de 2026 dona el 28 de febrer de 2026.

## Llegeix una marca de temps Unix

[`datetime.from_timestamp`] converteix els segons des de 1970 en un valor en una zona, i `value:timestamp` torna a convertir un valor en segons:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Escriu durades

[`time.format_duration`] escriu un nombre de segons com a text, i [`time.parse_duration`] llegeix després aquest text:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Obtén l'hora actual

[`time.now`] retorna l'hora actual en segons des de 1970, amb una fracció. [`datetime.now`] retorna la data-hora actual en una zona. Tots dos canvien a cada crida, així que les proves els comproven amb un interval, no amb un valor:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## Què pot sortir malament

- `nil`, un missatge i el codi `invalid`: el text no és una data o una hora en les formes que accepta [`datetime.parse`]. Fes servir `layout` per a altres formes.
- Un nom de zona desconegut dona un error. Revisa l'escriptura a [`datetime.zones`].
- Una hora local que no existeix, com les 02:30 del 2026-03-08 a Nova York, avança fins a les 03:30, amb el desplaçament `-04:00`. Dona una zona i revisa el resultat quan canvien els rellotges.

## Vegeu també

- [Llegeix fitxers de configuració](settings.md): dates en fitxers TOML i YAML.
- [`@std.time`]: el rellotge i les durades d'un programa.
