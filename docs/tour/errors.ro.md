---
title: Erori
order: 70
---

# Erori

Până la finalul paginii poți ridica și prinde erori, poți atașa date la ele și poți urma convenția luna pentru eșecurile așteptate. O eroare este un apel la `error`, iar `pcall` ține locul lui `try`.

## Ridicare și prindere

`error(value)` desfășoară stiva. Valoarea poate fi orice valoare Lua. `pcall(f, ...)` returnează `true` și rezultatele lui `f`, sau `false` și valoarea erorii. O eroare pe care nimeni nu o prinde oprește scriptul: luna afișează mesajul și un traceback și iese cu un cod diferit de zero:

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Unde indică mesajul

Pentru un șir, `error` adaugă poziția unui loc din stiva de apeluri, aleasă de al doilea argument. Nivelul `1` (implicit) este linia care a apelat `error`. Nivelul `2` este linia care a apelat funcția ta, ceea ce este potrivit pentru verificarea argumentelor. Nivelul `0` nu adaugă nimic:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` returnează toate argumentele când `value` este adevărat. În caz contrar ridică `message`, sau `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Handlere și ridicarea din nou

`xpcall(f, handler)` apelează `handler` la locul erorii, înainte ca stiva să se desfășoare. Transmite `debug.traceback` ca să obții stiva. În Lua 5.1, `xpcall` nu transmite argumente lui `f`, deci învelește apelul. Ca să tratezi o eroare doar în unele cazuri, prinde-o și ridic-o din nou cu nivelul `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Eșecurile așteptate returnează un cod

O funcție care eșuează dintr-un motiv obișnuit, cum este un fișier lipsă, nu ridică o eroare. Returnează `nil`, un mesaj și un cod stabil. luna numește aceasta convenția erorilor, iar fiecare modul [`@std`](../std/index.md) o respectă. Codul este pentru programul tău, iar mesajul este pentru oameni:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Ca să te oprești la un eșec, învelește apelul în `assert`; acesta primește mesajul ca al doilea argument:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

O greșeală de argument, cum este un număr acolo unde trebuie o cale, este o eroare în codul tău, deci funcția ridică o eroare. [Biblioteca standard](../concepts/std.md) explică pe larg convenția.

Urmează: [Module și require](modules.md).
