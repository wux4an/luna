---
title: Lucrează cu date și fusuri orare
order: 210
---

# Lucrează cu date și fusuri orare

[`@std.datetime`] analizează, formatează și convertește date și ore, cu fusurile orare din baza IANA pe care o include luna. [`@std.time`] dă ora curentă și duratele unui program. O dată cu oră care are fus își păstrează fusul, deci o conversie într-un alt fus dă același moment în acel fus.

## Analizează o dată și o oră

[`datetime.parse`] citește text ISO 8601 și RFC 3339. Un text fără decalaj este o dată-oră locală. Dă `zone` ca să spui în ce fus este:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

Decalajul `-04:00` este decalajul de ora de vară al New York-ului în acea dată. Luna îl alege din fus, nu din text.

## Convertește într-un alt fus

`value:to_zone` returnează același moment într-un alt fus. Rezultatul lui `value:format` arată decalajul acelui fus:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formatează cu un model

`value:format` primește un model, adică un șir de directive `strftime` ca `%Y`, `%m` și `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Ca să citești o dată după un model, dă modelul lui [`datetime.parse`] ca `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Adună și compară

`value:add` mută o dată cu ani, luni, săptămâni, zile, ore, minute sau secunde. `value:diff` dă diferența dintre două valori:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Când ziua nu există în luna țintă, rezultatul este ultima zi a acelei luni. Adunarea unei luni la 31 ianuarie 2026 dă 28 februarie 2026.

## Citește un timestamp Unix

[`datetime.from_timestamp`] transformă secundele de la 1970 într-o valoare într-un fus, iar `value:timestamp` transformă o valoare înapoi în secunde:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Scrie durate

[`time.format_duration`] scrie un număr de secunde ca text, iar [`time.parse_duration`] citește înapoi textul respectiv:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Obține ora curentă

[`time.now`] returnează ora curentă în secunde de la 1970, cu fracțiuni. [`datetime.now`] returnează data-ora curentă într-un fus. Ambele se schimbă la fiecare apel, deci testele le verifică față de un interval, nu față de o valoare:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## Ce poate merge prost

- `nil`, un mesaj și codul `invalid`: textul nu este o dată sau o oră în formele pe care le acceptă [`datetime.parse`]. Folosește `layout` pentru alte forme.
- Un nume de fus necunoscut dă o eroare. Verifică scrierea în [`datetime.zones`].
- O oră locală care nu există, cum ar fi 02:30 pe 2026-03-08 în New York, se mută înainte la 03:30, cu decalajul `-04:00`. Dă un fus și verifică rezultatul când se schimbă ceasurile.

## Vezi și

- [Citește fișierele de configurare](settings.md): date în fișiere TOML și YAML.
- [`@std.time`]: ceasul și duratele unui program.
