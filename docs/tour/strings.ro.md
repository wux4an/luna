---
title: Șiruri și tipare
order: 60
---

# Șiruri și tipare

Până la finalul paginii poți folosi modulul `string`, poți formata text și poți căuta și înlocui cu tipare Lua. Șirurile au o metatabelă, deci `s:upper()` este `string.upper(s)`. Un literal are nevoie de paranteze: `("ab"):rep(3)`.

## Funcții de bază

Pozițiile încep de la 1, iar o poziție negativă numără de la sfârșit. `sub(i, j)` include ambele capete:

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

## Formatare

`string.format` funcționează ca `printf` din C. `%d` taie partea fracționară. `%s` acceptă șiruri și numere și ridică o eroare pentru `nil` și tabele, deci înfășoară-le în `tostring`. `%q` scrie un șir ca cod Lua:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Găsirea textului

`find(pattern, init, plain)` returnează prima și ultima poziție a primei potriviri, sau `nil`. Cu `plain` adevărat, nu interpretează tipare. `match` returnează textul potrivit, sau capturile:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Clase de caractere

| Clasă | Se potrivește cu | Complement |
|---|---|---|
| `.` | orice caracter | |
| `%a` | literă | `%A` |
| `%d` | cifră | `%D` |
| `%l` `%u` | literă mică, literă mare | `%L` `%U` |
| `%s` | spațiu alb | `%S` |
| `%w` | literă sau cifră | `%W` |
| `%p` | semn de punctuație | `%P` |
| `%c` | caracter de control | `%C` |
| `%x` | cifră hexazecimală | `%X` |

`%` înaintea unui caracter care nu este literă se potrivește cu acel caracter: `%.` este un punct, `%%` un semn de procent. O mulțime `[...]` se potrivește cu un caracter din cele listate, cu intervale și clase. `[^...]` se potrivește cu oricare altul:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Repetare, ancore și capturi

Un cuantificator se aplică unei clase sau unei mulțimi, niciodată unui grup: `*` (zero sau mai multe), `+` (una sau mai multe), `-` (zero sau mai multe, cât mai puține) și `?` (zero sau una). `^` ancorează la început, iar `$` la sfârșit. `()` capturează, iar `()` gol capturează o poziție:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Încă două elemente: `%bxy` potrivește o pereche echilibrată, iar `%f[set]` este o frontieră, adică locul în care caracterul dinainte nu este în `set`, iar cel de după este. Funcționează în Lua 5.1, dar manualul nu o documentează:

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterare și înlocuire

`gmatch` returnează un iterator peste potriviri (capturile, sau întreaga potrivire). `gsub(pattern, replacement, max)` returnează șirul și numărul de înlocuiri. Într-un șir de înlocuire, `%1` până la `%9` inserează capturi, `%0` întreaga potrivire, iar `%%` un semn de procent. Un tabel se caută după primul captură, iar o funcție este apelată cu capturile; `nil` sau `false` păstrează potrivirea:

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

## Tiparele nu sunt expresii regulate

Tiparele nu au alternanță, nu au grupuri repetate și nu au `{n,m}`. Un `|` este un caracter obișnuit:

```lua
("dog"):find("cat|dog") --> nil
```

Pentru expresii regulate, folosește [`@std.regex`](../std/text.md) (PCRE2). Pentru gramatici, folosește [`@std.peg`](../std/text.md).

## Crearea unui șir lung

Fiecare `..` copiază ambele părți, deci adăugarea într-o buclă devine lentă. Strânge bucățile într-un tabel și unește-le o singură dată:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Urmează: [Erori](errors.md).
