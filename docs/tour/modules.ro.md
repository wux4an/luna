---
title: Module și require
order: 80
---

# Module și require

Până la finalul paginii poți împărți un program în fișiere, știi unde caută luna fișierele și poți rula cod în propriul mediu.

## Un modul este un fișier care returnează o valoare

Un modul este un fișier Lua care returnează o valoare, de obicei un tabel cu funcții. Variabilele locale rămân private; doar tabelul returnat este public. Nu crea globale într-un modul:

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salvează-l lângă scriptul tău și încarcă-l cu `require("greet")`. Un punct în nume înseamnă un director: `require("util.text")` încarcă `util/text.lua`.

## De unde caută luna

În `luna run`, luna caută în directorul scriptului și în directorul lui `lib/`, și nicăieri altundeva pe disc. Căutarea pornește de la script, nu de la directorul de lucru. Într-un proiect făcut cu [`luna init`](../start/project.md), `src/main.lua` încarcă `src/greet.lua` în același fel, iar `luna test` adaugă același director. [Proiecte și rădăcini](../concepts/roots.md) are detaliile. Un modul lipsă ridică o eroare care listează locurile încercate:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Încărcare o singură dată

Prima `require` rulează fișierul și păstrează rezultatul în `package.loaded`. Apelurile ulterioare returnează valoarea păstrată. `package.preload` ține funcții încărcătoare care rulează înainte de orice căutare în fișiere. Un modul care nu returnează nimic este păstrat ca `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Două module care se cer reciproc într-o buclă primesc un tabel neterminat: mută codul comun într-un al treilea modul.

## Module standard

Modulele care vin cu luna sunt `@std.<name>`, iar `std.<name>` este un alias pentru același modul. Într-un binar făcut cu `luna build`, ele sunt în interiorul binarului. Fiecare modul are o pagină în [biblioteca standard](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Cod din șiruri și medii

`loadstring(text, name)` compilează textul și returnează o funcție, sau `nil` și un mesaj. `loadfile` face același lucru pentru un fișier, iar `dofile` îl și rulează. În Lua 5.1, fiecare funcție are un mediu, tabelul în care trăiesc numele ei globale (implicit `_G`). `setfenv(f, env)` îl schimbă, iar `getfenv(f)` îl citește; așa rulezi cod într-un sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Un mediu gol ascunde fiecare funcție, chiar și `print`: copiază în el numele pe care le permiți. Funcția `module(name, ...)` din Lua 5.1 creează globale, iar versiunile mai noi au eliminat-o. Returnează în schimb un tabel.

Urmează: [Metatabele și obiectele](objects.md).
