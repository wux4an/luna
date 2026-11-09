---
title: Concurență
order: 60
---

# Concurență

Luna rulează sarcini cu [`@std.async`]. O sarcină este o funcție care poate aștepta ceva, cum ar fi un cronometru, un fișier, un socket sau alt program, în timp ce celelalte sarcini continuă să ruleze. Sarcinile rulează pe un singur fir de execuție, decât dacă pornești un fir în mod intenționat cu [`async.thread`]. Scrii cod care se citește de sus în jos, iar o așteptare arată ca un apel obișnuit.

Designul are trei părți. Fiecare răspunde unei probleme pe care alte sisteme o rezolvă altfel.

## Așteptările rulează celelalte sarcini

O funcție care așteaptă își păstrează semnătura obișnuită, în interiorul unei sarcini și în afara ei. `time.sleep` este un exemplu, iar [`@std.process`] și [`@std.net`] așteaptă în același mod. Când codul principal așteaptă, luna rulează celelalte sarcini până se termină așteptarea. Nu scrii un ciclu de evenimente. Unele limbaje marchează astfel de funcții cu un cuvânt cheie, precum `async`. Lua nu are un asemenea cuvânt cheie, deci luna păstrează funcția așa cum este.

## Grupurile își termină sarcinile

`group` din [`@std.async`] pornește sarcini și așteaptă până se termină toate. Returnează rezultatele în ordinea în care le-ai pornit, nu în ordinea în care s-au terminat:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

Când o sarcină eșuează, grupul anulează celelalte și ridică eroarea. O sarcină vecină care așteaptă cinci secunde nu întârzie eșecul. Aceeași regulă împiedică o sarcină să supraviețuiască codului care a pornit-o.

[`async.timeout`] rulează o funcție cu o limită de timp. Returnează `nil`, un mesaj și codul `timeout` când timpul se termină:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Unde poate avea loc o așteptare

O așteptare funcționează în interiorul unei sarcini, în interiorul unei corutine și în interiorul `pcall`. Runtime-ul luna lasă o așteptare să treacă prin `pcall` și `coroutine.wrap`, deci un `pcall` în jurul unei așteptări nu o oprește:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

O așteptare nu poate avea loc în iteratorul unui `for` generic sau într-o metametodă. Lua 5.1 apelează aceste funcții din C, iar un apel C nu poate ceda controlul. Luna raportează problema cu un mesaj clar:

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

Soluția este să apelezi tu iteratorul într-un ciclu `while`, astfel încât așteptarea să aibă loc în cod obișnuit.

Vezi și: [Corutine](../tour/coroutines.md) pentru mecanismul de dedesubt și [Așteptări prin pcall](../curiosities/yields.md) pentru modul în care luna lasă o așteptare să treacă prin `pcall`.
