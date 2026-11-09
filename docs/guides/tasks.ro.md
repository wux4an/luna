---
title: Rulează lucruri în același timp
order: 180
---

# Rulează lucruri în același timp

[`@std.async`] rulează funcții ca sarcini (tasks). O sarcină rulează cât timp codul care a pornit-o așteaptă, deci un program poate aștepta mai multe apeluri de rețea sau temporizatoare deodată. Așteptarea este explicită: un apel precum [`async.sleep`] sau `task:wait` lasă celelalte sarcini să ruleze. Acest ghid pornește o sarcină, rulează mai multe funcții împreună, setează o limită de timp și transmite valori între sarcini.

## Pornește o sarcină și așteapt-o

[`async.spawn`] pornește o funcție ca sarcină și revine imediat. `task:wait` așteaptă ca sarcina să se termine și returnează ce a returnat funcția:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Rulează mai multe funcții împreună

[`async.all`] rulează funcțiile sale în același timp și returnează rezultatele lor în ordinea funcțiilor. Dacă una dintre ele ridică o eroare, celelalte sunt anulate și eroarea este ridicată:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] așteaptă și el toate funcțiile, dar nu ridică niciodată o eroare. Dă un rezultat pentru fiecare funcție, ca programul să decidă ce face cu eșecurile.

## Setează o limită de timp

[`async.timeout`] rulează o funcție cu o limită în secunde. Când limita expiră prima, returnează `nil`, un mesaj și codul `timeout`. Tot ce a pornit funcția este anulat:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Transmite valori între sarcini

[`async.channel`] este o coadă între sarcini. Un producător trimite valori, iar un consumator le primește în ordine. `channel:close` îi spune consumatorului că nu mai vin valori. Apoi `channel:receive` returnează `nil` cu codul `closed`:

```lua
local async = require("@std.async")

local ch = async.channel()
async.spawn(function()
  for i = 1, 3 do ch:send(i) end
  ch:close()
end)

local total = 0
while true do
  local value = ch:receive()
  if value == nil then break end
  total = total + value
end
total --> 6
```

## Așteaptă un grup de sarcini

[`async.group`] rulează o funcție care pornește sarcini cu `g:spawn`. Grupul revine când toate sarcinile sale s-au terminat. Folosește-l când sarcinile aparțin unei aceleiași munci și trebuie să se termine toate înainte să se termine munca:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## Ce poate merge greșit

- `cannot wait inside a for iterator` (`E0220`): o sarcină așteaptă în iteratorul unui `for` generic. Lua 5.1 nu poate suspenda acolo. Apelează iteratorul manual, într-o buclă `while`.
- O sarcină care ridică o eroare și de care nu așteaptă nimeni își afișează eroarea pe stderr. Așteaptă sarcinile care contează.
- O sarcină care nu se termină niciodată ține programul în funcțiune. Dă-i un [`async.timeout`] sau o cale de a se opri.

## Vezi și

- [Folosește o bază de date](database.md): partajarea unei baze de date între sarcini.
- [Rulează alte programe](processes.md): așteptarea programelor care rulează în același timp.
