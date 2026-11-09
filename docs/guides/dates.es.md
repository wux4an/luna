---
title: Trabajar con fechas y zonas horarias
order: 210
---

# Trabajar con fechas y zonas horarias

[`@std.datetime`] analiza, formatea y convierte fechas y horas, con las zonas horarias de la base de datos IANA que incluye luna. [`@std.time`] da la hora actual y las duraciones de un programa. Una fecha-hora que tiene zona conserva su zona, así que una conversión a otra zona da el mismo instante en esa zona.

## Analizar una fecha y una hora

[`datetime.parse`] lee texto ISO 8601 y RFC 3339. El texto sin desfase es una fecha-hora local. Pasa `zone` para indicar en qué zona está:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:format() --> "2026-03-08T09:00:00-04:00"
```

El desfase `-04:00` es el de horario de verano de Nueva York en esa fecha. Luna lo elige a partir de la zona, no del texto.

## Convertir a otra zona

`value:to_zone` devuelve el mismo instante en otra zona. El resultado de `value:format` muestra el desfase de esa zona:

```lua
local datetime = require("@std.datetime")

local meeting = assert(datetime.parse("2026-03-08 09:00", { zone = "America/New_York" }))
meeting:to_zone("Europe/Madrid"):format() --> "2026-03-08T14:00:00+01:00"
```

## Formatear con un patrón

`value:format` toma un patrón, que es una cadena de directivas de `strftime` como `%Y`, `%m` y `%d`:

```lua
local datetime = require("@std.datetime")

local day = datetime.date(2026, 3, 8)
day:format("%d/%m/%Y") --> "08/03/2026"
```

Para leer una fecha con un patrón, pasa el patrón a [`datetime.parse`] como `layout`:

```lua
local datetime = require("@std.datetime")

local day = assert(datetime.parse("08/03/2026", { layout = "%d/%m/%Y" }))
day:format() --> "2026-03-08"
```

## Sumar y comparar

`value:add` mueve una fecha por años, meses, semanas, días, horas, minutos o segundos. `value:diff` da la diferencia entre dos valores:

```lua
local datetime = require("@std.datetime")

local start = datetime.date(2026, 3, 8)
start:add({ days = 30 }):format() --> "2026-04-07"
datetime.date(2026, 1, 31):add({ months = 1 }):format() --> "2026-02-28"
```

Cuando el día no existe en el mes de destino, el resultado es el último día de ese mes. Sumar un mes al 31 de enero de 2026 da el 28 de febrero de 2026.

## Leer una marca de tiempo Unix

[`datetime.from_timestamp`] convierte los segundos desde 1970 en un valor en una zona, y `value:timestamp` convierte un valor de vuelta en segundos:

```lua
local datetime = require("@std.datetime")

local t = datetime.from_timestamp(0)
t:format() --> "1970-01-01T00:00:00Z"
t:timestamp() --> 0
```

## Escribir duraciones

[`time.format_duration`] escribe un número de segundos como texto, y [`time.parse_duration`] lee ese texto de vuelta:

```lua
local time = require("@std.time")

time.format_duration(90) --> "1m30s"
time.parse_duration("1h30m") --> 5400
```

## Obtener la hora actual

[`time.now`] devuelve la hora actual en segundos desde 1970, con fracción. [`datetime.now`] devuelve la fecha-hora actual en una zona. Ambas cambian en cada llamada, así que las pruebas las comparan con un rango, no con un valor:

```lua no-run
local datetime = require("@std.datetime")
local time = require("@std.time")

local started = time.now()
print(datetime.now("Europe/Madrid"):format())
print(time.now() - started)
```

## Qué puede salir mal

- `nil`, un mensaje y el código `invalid`: el texto no es una fecha ni una hora en las formas que acepta [`datetime.parse`]. Usa `layout` para otras formas.
- Un nombre de zona desconocido da un error. Revisa la escritura contra [`datetime.zones`].
- Una hora local que no existe, como las 02:30 del 8 de marzo de 2026 en Nueva York, avanza a las 03:30, con el desfase `-04:00`. Indica una zona y revisa el resultado cuando cambien los relojes.

## Ver también

- [Leer archivos de configuración](settings.md): fechas en archivos TOML y YAML.
- [`@std.time`]: el reloj y las duraciones de un programa.
