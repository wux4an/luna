---
title: Rulează alte programe
order: 190
---

# Rulează alte programe

[`@std.process`] rulează alte programe și citește ce afișează ele, sau le pornește și comunică cu ele cât timp rulează. Dă programul și argumentele lui ca listă. Exemplele de mai jos rulează chiar `luna`, care este mereu acolo, deci pot rula în teste. Celelalte programe urmează același model.

## Rulează un program și citește ieșirea lui

[`process.run`] rulează un program până la final și returnează rezultatul. Rezultatul conține codul de ieșire în `code`, ieșirea în `stdout` și `stderr`, și indicatorul `ok`, care este `true` pentru codul `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Pentru [`process.run`], un program care se termină cu alt cod nu este o eroare. Verifică `ok` sau `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] este forma scurtă pentru un program care trebuie să reușească. Returnează ieșirea sau `nil`, cu un mesaj și un cod, când programul eșuează.

## Setează directorul și o limită de timp

Dă `cwd` ca să rulezi programul într-un alt director. Dă `timeout` în secunde, iar programul este oprit când timpul s-a scurs. Rezultatul are atunci `timed_out` setat:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Vorbește cu un program care rulează

[`process.spawn`] pornește programul și revine imediat. Cu `stdin = "pipe"` și `stdout = "pipe"`, intrarea și ieșirea programului sunt canale (pipe) pe care programul le poate citi și scrie cât timp rulează. Așteaptă programul cu `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## Ce poate merge greșit

- `not_found`: programul nu este în `PATH`. Dă calea lui completă sau verifică scrierea.
- `permission`: fișierul nu este executabil. Verifică modul lui cu [`fs.stat`].
- Un program care așteaptă date de intrare nu se termină. Dă o valoare lui `stdin`, închide-l sau dă un `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Vezi și

- [Rulează lucruri în același timp](tasks.md): așteptarea mai multor programe deodată.
- [Citește, scrie și urmărește fișiere](files.md): fișierele pe care le citesc și le scriu programele.
