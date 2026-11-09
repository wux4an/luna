---
title: Renderizar texto y HTML
order: 240
---

# Renderizar texto y HTML

[`@std.template`] rellena un texto con datos. Una plantilla es una cadena con etiquetas `<% %>` que contienen código Lua. Su etiqueta de salida, `<%= %>`, escapa el valor para HTML, así que el texto de un usuario no puede añadir una etiqueta a la página. [`@std.html`] analiza y escapa HTML para los casos que una plantilla no cubre.

## Rellenar una plantilla con datos

[`template.render`] compila una plantilla y la rellena con una tabla de datos. Una etiqueta `<%= %>` escribe el valor de su expresión:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Escapar valores para HTML

`<%= %>` escapa los caracteres `&`, `<`, `>`, `"` y `'`. Un valor que contiene marcado se escribe como texto, no como etiqueta:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Usa `<%- %>` solo para un valor que tú mismo hayas comprobado. Escribe el valor sin escapar.

## Repetir una parte de la plantilla

El código dentro de `<% %>` se ejecuta en la plantilla. Un bucle repite el texto entre sus etiquetas:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compilar una plantilla una vez

Un programa que renderiza la misma plantilla muchas veces la compila una sola vez. [`template.compile`] devuelve una función que recibe los datos y devuelve el texto:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Leer una plantilla de un archivo

[`template.compile_file`] lee una plantilla con [`@std.fs`]. Una plantilla puede nombrar otra plantilla con `include`, y los nombres son relativos al archivo. Guarda las plantillas en un directorio, e incrústalas con [`@std.embed`] cuando el programa se distribuya como binario.

## Analizar HTML

[`html.parse`] lee un documento HTML, y nunca falla: corrige las etiquetas que no se cierran en el orden correcto, como lo hace un navegador. [`html.escape`] escapa texto para una página HTML, y [`html.unescape`] convierte las entidades de HTML de nuevo en caracteres:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## Qué puede salir mal

- Una plantilla con una etiqueta que no se cierra devuelve `nil`, un mensaje y un código. Lee el mensaje: indica la línea de la plantilla.
- Una etiqueta `<%- %>` con texto de usuario permite que ese texto escriba marcado en la página. Usa `<%= %>` para el texto de usuario.
- Un valor que la plantilla no tiene es `nil`, y `<%= %>` escribe una cadena vacía para él. Comprueba los datos antes de renderizar.

## Ver también

- [Traducir un programa](translate.md): texto traducido en plantillas.
- [Servir HTTP](server.md): enviar la página renderizada como respuesta de una ruta.
