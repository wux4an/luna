---
title: Cadenes i patrons
order: 60
---

# Cadenes i patrons

Al final d'aquesta pàgina sabràs usar el mòdul `string`, formatar text, i cercar i substituir amb patrons de Lua. Les cadenes tenen una metataula, així que `s:upper()` és `string.upper(s)`. Un literal necessita parèntesis: `("ab"):rep(3)`.

## Funcions bàsiques

Les posicions comencen a 1, i una posició negativa compta des del final. `sub(i, j)` inclou els dos extrems:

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

## Format

`string.format` funciona com el `printf` de C. `%d` talla la part fraccionària. `%s` accepta cadenes i nombres, i llança un error per a `nil` i per a taules, així que envolta'ls amb `tostring`. `%q` escriu una cadena com a codi Lua:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Trobar text

`find(pattern, init, plain)` retorna la primera i l'última posició de la primera coincidència, o `nil`. Amb `plain` a cert, no llegeix patrons. `match` retorna el text coincident, o les captures:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Classes de caràcters

| Classe | Coincideix amb | Complementària |
|---|---|---|
| `.` | qualsevol caràcter | |
| `%a` | lletra | `%A` |
| `%d` | dígit | `%D` |
| `%l` `%u` | lletra minúscula, majúscula | `%L` `%U` |
| `%s` | espai en blanc | `%S` |
| `%w` | lletra o dígit | `%W` |
| `%p` | puntuació | `%P` |
| `%c` | caràcter de control | `%C` |
| `%x` | dígit hexadecimal | `%X` |

`%` davant d'un caràcter que no és lletra coincideix amb aquell caràcter: `%.` és un punt, `%%` un signe de percentatge. Un conjunt `[...]` coincideix amb un dels caràcters de la llista, amb rangs i classes. `[^...]` coincideix amb qualsevol altre:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Repeticions, àncores i captures

Un quantificador s'aplica a una sola classe o conjunt, mai a un grup: `*` (zero o més), `+` (un o més), `-` (zero o més, les menys possibles) i `?` (zero o un). `^` ancora al principi i `$` al final. `()` captura, i `()` buit captura una posició:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Dos elements més: `%bxy` coincideix amb una parella equilibrada, i `%f[set]` és una frontera, el punt on el caràcter anterior no és a `set` i el següent sí (funciona a Lua 5.1, però el manual no ho documenta):

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterar i substituir

`gmatch` retorna un iterador sobre les coincidències (les captures, o la coincidència completa). `gsub(pattern, replacement, max)` retorna la cadena i el nombre de substitucions. En una cadena de reemplaçament, `%1` a `%9` insereixen captures, `%0` la coincidència completa i `%%` un signe de percentatge. Una taula es consulta amb la primera captura, i una funció es crida amb les captures; `nil` o `false` manté la coincidència:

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

## Els patrons no són expressions regulars

Els patrons no tenen alternança, ni grups repetits, ni `{n,m}`. Un `|` és un caràcter normal:

```lua
("dog"):find("cat|dog") --> nil
```

Per a expressions regulars, usa [`@std.regex`](../std/text.md) (PCRE2). Per a gramàtiques, usa [`@std.peg`](../std/text.md).

## Construir una cadena llarga

Cada `..` copia els dos costats, així que afegir dins d'un bucle va lent. Recull els trossos en una taula i uneix-los d'una sola vegada:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Següent: [Errors](errors.md).
