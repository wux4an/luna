---
title: Stringhe e pattern
order: 60
---

# Stringhe e pattern

Alla fine di questa pagina sai usare il modulo `string`, formattare testo, e cercare e sostituire con i pattern di Lua. Le stringhe hanno una metatabella, quindi `s:upper()` equivale a `string.upper(s)`. Un letterale richiede le parentesi: `("ab"):rep(3)`.

## Funzioni di base

Le posizioni partono da 1, e una posizione negativa conta dalla fine. `sub(i, j)` include entrambi gli estremi:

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

## Formattazione

`string.format` funziona come `printf` del C. `%d` tronca la parte frazionaria. `%s` accetta stringhe e numeri, e solleva un errore per `nil` e le tabelle, quindi avvolgili in `tostring`. `%q` scrive una stringa come codice Lua:

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Trovare il testo

`find(pattern, init, plain)` restituisce la prima e l'ultima posizione della prima corrispondenza, oppure `nil`. Con `plain` a true, non interpreta i pattern. `match` restituisce il testo corrispondente, oppure le catture:

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Classi di caratteri

| Classe | Corrisponde a | Complemento |
|---|---|---|
| `.` | qualsiasi carattere | |
| `%a` | lettera | `%A` |
| `%d` | cifra | `%D` |
| `%l` `%u` | lettera minuscola, maiuscola | `%L` `%U` |
| `%s` | spazio bianco | `%S` |
| `%w` | lettera o cifra | `%W` |
| `%p` | punteggiatura | `%P` |
| `%c` | carattere di controllo | `%C` |
| `%x` | cifra esadecimale | `%X` |

`%` davanti a un carattere che non è una lettera corrisponde a quel carattere: `%.` è un punto, `%%` un segno di percentuale. Un insieme `[...]` corrisponde a uno dei caratteri elencati, con intervalli e classi. `[^...]` corrisponde a qualsiasi altro carattere:

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Ripetizioni, ancore e catture

Un quantificatore si applica a una sola classe o insieme, mai a un gruppo: `*` (zero o più), `+` (uno o più), `-` (zero o più, il minimo possibile) e `?` (zero o uno). `^` ancora all'inizio e `$` alla fine. `()` cattura, e `()` vuoto cattura una posizione:

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Altri due elementi: `%bxy` corrisponde a una coppia bilanciata, e `%f[set]` è una frontiera, il punto in cui il carattere precedente non è in `set` e quello successivo sì (funziona in Lua 5.1, ma il manuale non lo documenta):

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Iterare e sostituire

`gmatch` restituisce un iteratore sulle corrispondenze (le catture, oppure l'intera corrispondenza). `gsub(pattern, replacement, max)` restituisce la stringa e il numero di sostituzioni. In una stringa di sostituzione, `%1` fino a `%9` inseriscono le catture, `%0` l'intera corrispondenza e `%%` un segno di percentuale. Una tabella viene consultata con la prima cattura, e una funzione viene chiamata con le catture; `nil` o `false` mantengono la corrispondenza:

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

## I pattern non sono espressioni regolari

I pattern non hanno alternanza, gruppi ripetuti né `{n,m}`. Un `|` è un carattere ordinario:

```lua
("dog"):find("cat|dog") --> nil
```

Per le espressioni regolari usa [`@std.regex`](../std/text.md) (PCRE2). Per le grammatiche usa [`@std.peg`](../std/text.md).

## Costruire una stringa lunga

Ogni `..` copia entrambi i lati, quindi aggiungere in un ciclo diventa lento. Raccogli i pezzi in una tabella e uniscili una volta sola:

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Avanti: [Errori](errors.md).
