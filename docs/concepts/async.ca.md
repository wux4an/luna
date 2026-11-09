---
title: Concurrència
order: 60
---

# Concurrència

Luna executa tasques amb [`@std.async`]. Una tasca és una funció que pot esperar alguna cosa, com un temporitzador, un fitxer, un socket o un altre programa, mentre les altres tasques continuen. Les tasques s'executen en un sol fil, tret que n'inicïis un de manera deliberada amb [`async.thread`]. Escrius codi que es llegeix de dalt a baix, i una espera sembla una crida normal.

El disseny té tres parts. Cadascuna respon a un problema que altres sistemes resolen d'una altra manera.

## Les esperes executen les altres tasques

Una funció que espera manté la seva signatura habitual, dins d'una tasca i fora d'una. `time.sleep` n'és un exemple, i [`@std.process`] i [`@std.net`] esperen de la mateixa manera. Quan el teu codi principal espera, luna executa les altres tasques fins que l'espera acaba. No escrius un bucle d'esdeveniments. Alguns llenguatges marquen aquestes funcions amb una paraula clau com `async`. Lua no té aquesta paraula clau, així que luna manté la funció tal com és.

## Els grups acaben les seves tasques

El `group` de [`@std.async`] inicia tasques i espera fins que totes acaben. Retorna els seus resultats en l'ordre en què les vas iniciar, no en l'ordre en què van acabar:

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

Quan una tasca falla, el grup cancel·la les altres i llança l'error. Una germana que espera cinc segons no retarda el fracàs. La mateixa regla evita que una tasca sobrevisqui al codi que l'ha iniciada.

[`async.timeout`] executa una funció amb un límit de temps. Retorna `nil`, un missatge i el codi `timeout` quan s'acaba el temps:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## On pot passar una espera

Una espera funciona dins d'una tasca, dins d'una corrutina i dins de `pcall`. El runtime de luna deixa que una espera passi a través de `pcall` i de `coroutine.wrap`, de manera que un `pcall` al voltant d'una espera no la atura:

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

Una espera no pot passar dins de l'iterador d'un bucle `for` genèric, ni dins d'un metamètode. Lua 5.1 crida aquestes funcions des de C, i una crida de C no pot cedir el control. Luna informa del problema amb un missatge clar:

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

La solució és cridar tu mateix l'iterador, dins d'un bucle `while`, perquè l'espera passi en codi normal.

Vegeu també: [Corrutines](../tour/coroutines.md) per al mecanisme que hi ha a sota, i [Esperes a través de pcall](../curiosities/yields.md) per a com luna deixa que una espera passi per `pcall`.
