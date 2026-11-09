---
title: Incluir archivos dentro del binario
order: 100
---

# Incluir archivos dentro del binario

[`@std.embed`] mete archivos dentro de un binario. Un programa que `luna build` produce puede leer un esquema, una plantilla o una página web desde dentro de sí mismo, así que el binario corre sin ningún otro archivo a su lado. Esta guía incrusta un archivo y un conjunto de archivos, y los lee.

Los ejemplos de abajo necesitan archivos junto al script. Sus bloques no se ejecutan en las pruebas, así que se muestran tal como están escritos.

## Incrustar un archivo

[`embed.file`] declara un archivo y devuelve su contenido. Dale una ruta literal, una cadena escrita en el código, para que `luna build` encuentre el archivo. Con `schema.sql` junto al script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Bajo `luna run`, el archivo se lee del disco cuando se ejecuta la llamada. En un binario, el archivo está dentro del programa, y el disco no se lee.

## Incrustar un conjunto de archivos

[`embed.files`] declara cada archivo que coincide con sus patrones. Devuelve un sistema de archivos de solo lectura con las funciones `read`, `list`, `exists` y `size`. Los patrones usan las reglas de [`pattern.match`]. Con los archivos `static/index.html` y `static/style.css` junto al script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Compilar un binario con los archivos

`luna build` encuentra las llamadas a `embed.file` y `embed.files` en el programa, y lee los archivos al compilar. Un binario compilado así corre en cualquier lugar, incluso después de borrar el directorio:

```sh
luna build app.lua -o app
```

Los argumentos de `embed` deben ser cadenas literales. Una ruta que se construye en tiempo de ejecución, como `embed.file(dir .. "/x.sql")`, no la encuentra `luna build`, y el binario falla cuando se ejecuta la llamada.

## Qué puede salir mal

- Un patrón sin archivo coincidente es un error. `luna build` lo informa, y bajo `luna run` la llamada lanza un error.
- El lint `embed-unresolved` (`L1052`) informa una llamada que `luna build` no puede resolver, como una ruta que no es literal. Un lint de corrección detiene la compilación hasta que corrijas la llamada.
- Un archivo que cambia después de la compilación no está en el binario. Compila de nuevo para incrustar el texto cambiado.

## Ver también

- [Hacer un binario más pequeño](size.md): lo que añade cada archivo al binario.
- [Leer, escribir y vigilar archivos](files.md): leer archivos en tiempo de ejecución, desde el disco.
