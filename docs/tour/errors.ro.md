---
title: Erori
order: 50
---

# Erori

`error` oprește programul cu o valoare. Cel mai des valoarea este un mesaj. `pcall` rulează o funcție și prinde o eroare, astfel încât programul merge mai departe:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

Al doilea argument al lui `error` spune unde indică mesajul. `0` nu adaugă o poziție, ca mai sus. `1`, implicit, adaugă fișierul și linia unde a fost apelat `error`. `2` numește apelantul. Valoarea poate fi orice valoare Lua, nu doar un șir:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` primește în schimb un handler. Handler-ul rulează când apare eroarea, iar rezultatul lui devine valoarea erorii. În Lua 5.1, `xpcall` nu trimite argumente suplimentare funcției, deci învelește apelul într-o funcție:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Verificarea unei valori cu assert

`assert(value, message)` întoarce `value` când este adevărată. Altfel ridică `message`. Folosește-o când un eșec trebuie să oprească programul:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Eșecurile așteptate întorc un cod

Funcțiile care pot eșua dintr-un motiv normal nu ridică eroare. Ele întorc `nil`, un mesaj și un cod stabil. luna numește asta convenția erorii, iar fiecare modul [`@std`](../std/index.md) o urmează. Codul îi spune programului tău ce să facă, iar mesajul este pentru oameni:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Când nu vrei să tratezi cazul, `assert` transformă eșecul într-o eroare:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argument greșit, de exemplu un număr acolo unde trebuie o cale, este o greșeală în codul tău. Funcția ridică o eroare pentru asta. [Biblioteca standard](../concepts/std.md) explică în întregime convenția.

Urmează: [Module și require](modules.md).
