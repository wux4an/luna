---
title: Module și require
order: 60
---

# Module și require

Un modul este un fișier Lua care întoarce o valoare, de obicei un tabel de funcții. `require` încarcă un modul după nume, îl rulează o singură dată și păstrează rezultatul. Acest fișier este un modul:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salvează-l lângă scriptul tău. Scriptul îl încarcă cu `require("greet")`, adică fișierul `greet.lua`. Un punct în nume înseamnă un director: `require("util.text")` încarcă `util/text.lua`. Luna caută în directorul scriptului și în directorul lui `lib/`.

Într-un proiect creat cu [`luna init`](../start/project.md), `src/main.lua` încarcă `src/greet.lua` în același fel, pentru că ambele fișiere sunt în `src/`.

## Încărcare o singură dată

A doua `require` a unui nume nu rulează fișierul din nou. Întoarce tabelul pe care l-a făcut primul apel:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Module standard

Modulele care vin cu luna se numesc `@std.<name>`. Numele `std.<name>` este un alias pentru același modul, deci ambele forme întorc un singur tabel:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Paginile acestea scriu modulele standard ca [`@std.json`] sau [`@std.fs`]. Fiecare modul are pagina lui în [biblioteca standard](../std/index.md).

Urmează: [Metatabele și obiectele](objects.md).
