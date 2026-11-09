---
title: Analizar texto
order: 200
---

# Analizar texto

Luna tiene cuatro herramientas para buscar texto, y cada una sirve para un trabajo distinto. Las funciones de cadenas de Lua buscan patrones sencillos. [`@std.pattern`] busca globs de nombres de archivo. [`@std.regex`] ejecuta expresiones regulares con PCRE2. [`@std.peg`] construye analizadores a partir de reglas. Para datos en un formato conocido, [`@std.csv`] y [`@std.markdown`] analizan documentos completos. Esta guía muestra cada una con un ejemplo corto.

## Buscar patrones sencillos con funciones de cadenas

`string.match` y `string.gsub` de Lua leen un patrón sencillo. Un patrón de Lua no es una expresión regular: no tiene alternativas, y `%` escapa sus caracteres mágicos:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Usa las funciones de Lua para formas cortas y fijas, como una clave y un valor. Usa [`@std.regex`] para alternativas, partes opcionales y clases Unicode.

## Buscar nombres de archivo con globs

[`pattern.match`] indica si una ruta coincide con un glob. `*` coincide con cualquier carácter dentro de un nombre, `**` coincide con cualquier número de directorios, y `{a,b}` coincide con cualquiera de las dos alternativas:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] conserva los nombres de una lista que coinciden. Las mismas reglas de glob se aplican a [`fs.glob`] y a [`@std.embed`].

## Buscar texto con una expresión regular

[`regex.test`] indica si un patrón coincide. [`regex.match`] devuelve la primera coincidencia. El índice `0` guarda la coincidencia completa, los grupos están en `1` y los siguientes, y un grupo con nombre también está bajo su nombre:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analiza un patrón una vez y devuelve un objeto con los mismos métodos. Guarda el objeto cuando un programa usa el patrón muchas veces. [`regex.gsub`] reemplaza coincidencias, y su reemplazo puede ser una función que recibe cada coincidencia:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Construir un analizador a partir de reglas

[`@std.peg`] es LPeg, una biblioteca de expresiones de análisis. Una regla es un valor, y las reglas se combinan con `*` (en secuencia), `+` (como elección) y `^` (como repetición). `peg.C` captura el texto que coincide con una regla:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Leer CSV

[`csv.decode`] devuelve las filas de un texto CSV como listas. Con `header = true`, la primera fila da el nombre de los campos, y cada fila es una tabla con esos nombres:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] hace lo contrario. Pone comillas a un campo que tiene una coma, una comilla o un salto de línea.

## Leer Markdown

[`markdown.to_html`] convierte Markdown a HTML. [`markdown.parse`] devuelve un árbol de sintaxis, que puedes cambiar antes de renderizarlo:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## Qué puede salir mal

- Un patrón de Lua que esperabas que funcionara como una expresión regular coincide menos de lo que quieres. Cambia a [`@std.regex`].
- [`regex.match`] lanza un error si el patrón no es válido al llamar a la función del módulo. Compila el patrón con [`regex.compile`] para comprobarlo antes, y lee el mensaje.
- Un campo entre comillas que no se cierra devuelve `nil`, un mensaje y el código `invalid`. Una comilla dentro de un campo entre comillas se escribe dos veces, como en `"say ""hi"""`.

## Ver también

- [Leer archivos de configuración](settings.md): los formatos estructurados que luna lee.
- [Renderizar texto y HTML](templates.md): la dirección contraria, de datos a texto.
