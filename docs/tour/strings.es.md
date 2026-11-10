---
title: Cadenas y patrones
order: 60
---

# Cadenas y patrones

Al terminar esta página podrás usar el módulo `string`, dar formato a un texto, y buscar y reemplazar con patrones de Lua. Las cadenas tienen una metatabla, así que `s:upper()` es `string.upper(s)`. Un literal necesita paréntesis: `("ab"):rep(3)`.

## Funciones básicas

Las posiciones empiezan en 1, y una posición negativa cuenta desde el final. `sub(i, j)` incluye los dos extremos:

```lua
local s = "hello"
s:sub(2, 4) --> "ell"
s:sub(-3) --> "llo"
s:upper() --> "HELLO"
s:reverse() --> "olleh"
("ab"):rep(3) --> "ababab"
("abc"):byte(1, -1) --> 97, 98, 99
string.char(72, 105) --> "Hi"
```

## Formato

`string.format` funciona como `printf` de C. `%d` descarta la parte decimal. `%s` acepta cadenas y números, y lanza un error con `nil` y con tablas, así que envuélvelos en `tostring`. `%q` escribe una cadena como código Lua:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Buscar texto

`find(pattern, init, plain)` devuelve la primera y la última posición de la primera coincidencia, o `nil`. Con `plain` en `true`, no interpreta patrones. `match` devuelve el texto coincidente, o las capturas:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Clases de caracteres

| Clase | Coincide con | Complemento |
|---|---|---|
| `.` | cualquier carácter | |
| `%a` | letra | `%A` |
| `%d` | dígito | `%D` |
| `%l` `%u` | letra minúscula, mayúscula | `%L` `%U` |
| `%s` | espacio en blanco | `%S` |
| `%w` | letra o dígito | `%W` |
| `%p` | signo de puntuación | `%P` |
| `%c` | carácter de control | `%C` |
| `%x` | dígito hexadecimal | `%X` |

`%` delante de un carácter que no es letra coincide con ese carácter: `%.` es un punto, `%%` un signo de porcentaje. Un conjunto `[...]` coincide con un carácter de la lista, con rangos y clases. `[^...]` coincide con cualquier otro:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Repetición, anclas y capturas

Un cuantificador se aplica a una sola clase o conjunto, nunca a un grupo: `*` (cero o más), `+` (uno o más), `-` (cero o más, las menos posibles) y `?` (cero o uno). `^` ancla al inicio y `$` al final. `()` captura, y `()` vacío captura una posición:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Dos elementos más: `%bxy` coincide con un par equilibrado, y `%f[set]` es una frontera, el lugar donde el carácter anterior no está en `set` y el siguiente sí (funciona en Lua 5.1, pero el manual no lo documenta):

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterar y reemplazar

`gmatch` devuelve un iterador sobre las coincidencias (las capturas, o la coincidencia completa). `gsub(pattern, replacement, max)` devuelve la cadena y el número de reemplazos. En una cadena de reemplazo, `%1` a `%9` insertan capturas, `%0` la coincidencia completa y `%%` un signo de porcentaje. Una tabla se consulta con la primera captura, y una función se llama con las capturas; `nil` o `false` mantienen la coincidencia:

```lua
local found = {}
for key, value in ("a=1, b=2"):gmatch("(%w+)=(%w+)") do
  found[#found + 1] = key .. ":" .. value
end
table.concat(found, " ") --> "a:1 b:2"

("hello world"):gsub("(%w+) (%w+)", "%2 %1") --> "world hello", 1
("$name is $age"):gsub("%$(%w+)", {name = "ada", age = 36}) --> "ada is 36", 2
("a1b2"):gsub("%d", function(d) return d * 2 end) --> "a2b4", 2
```

## Los patrones no son expresiones regulares

Los patrones no tienen alternancia, ni grupos repetidos, ni `{n,m}`. Un `|` es un carácter normal:

```lua
("dog"):find("cat|dog") --> nil
```

Para expresiones regulares, usa [`@std.regex`](../std/text.md) (PCRE2). Para gramáticas, usa [`@std.peg`](../std/text.md).

## Formar una cadena larga

Cada `..` copia ambos lados, así que añadir en un bucle se vuelve lento. Reúne los trozos en una tabla y únelos una sola vez:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Siguiente: [Errores](errors.md).
