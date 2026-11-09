---
title: Leer, escribir y vigilar archivos
order: 120
---

# Leer, escribir y vigilar archivos

[`@std.fs`] lee y escribe archivos, lista directorios y vigila cambios. [`@std.path`] construye y separa las rutas que usa. Cada función que puede fallar devuelve `nil`, un mensaje y un código, así que revisa el resultado antes de usarlo.

## Leer un archivo

[`fs.read`] devuelve el archivo completo como una cadena. Revisa el primer resultado, que es `nil` si falla:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Un archivo que no existe da `nil`, un mensaje y el código `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Escribir y añadir

[`fs.write`] crea el archivo o reemplaza su contenido. [`fs.append`] añade al final. Con `parents = true`, `fs.write` crea los directorios que faltan encima del archivo:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Con `atomic = true`, `fs.write` escribe un archivo temporal y lo renombra sobre el destino. Un lector ve entonces el texto anterior o el texto nuevo, nunca una parte de cada uno.

## Leer un archivo línea por línea

[`fs.lines`] devuelve un iterador sobre las líneas, sin sus saltos de línea. Se incluye una última línea que no termina en salto de línea:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Listar un directorio

[`fs.list`] devuelve los nombres de un directorio, ordenados. [`fs.walk`] devuelve cada entrada debajo de un directorio, en profundidad, y [`fs.glob`] devuelve las rutas que coinciden con un patrón:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Revisar una ruta

[`fs.exists`] indica si una ruta existe. [`fs.is_file`] y [`fs.is_dir`] indican qué es. [`fs.stat`] devuelve el tamaño en bytes, la fecha de modificación y el tipo de una ruta:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Construir rutas

[`path.join`] une sus partes con `/` y limpia el resultado. [`path.basename`], [`path.dirname`] y [`path.ext`] separan una ruta:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Usar un directorio temporal

[`fs.temp_dir`] crea un directorio que solo este usuario puede leer. Bórralo con [`fs.remove`] y `recursive = true` cuando termine el trabajo:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Vigilar cambios

[`fs.watch`] informa los archivos y directorios que cambian. Su iterador `events` espera el siguiente lote de cambios, así que el bucle de abajo corre hasta que el programa se detiene:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Cada evento tiene un `kind`, que puede ser `create`, `modify` o `remove`, y el `path` que cambió. Un guardado atómico es un `modify`.

## Qué puede salir mal

- `not_found`: la ruta no existe. Revisa la ruta antes de leerla.
- `permission`: el programa no puede leer ni escribir la ruta. Revisa los permisos con [`fs.stat`].
- `exists`: [`fs.mkdir`] encontró una ruta que ya existe. Usa `parents = true` para omitir los directorios existentes.

## Ver también

- [Leer archivos de configuración](settings.md): los formatos de los archivos de configuración.
- [Reiniciar en cada guardado](watch.md): cómo `luna run --watch` usa el mismo vigilante.
