---
title: Executa coses al mateix temps
order: 180
---

# Executa coses al mateix temps

[`@std.async`] executa funcions com a tasques. Una tasca s'executa mentre el codi que la va iniciar espera, així que un programa pot esperar diverses crides de xarxa o temporitzadors alhora. Esperar és explícit: una crida com [`async.sleep`] o `task:wait` deixa que les altres tasques s'executin. Aquesta guia inicia una tasca, executa diverses funcions juntes, fixa un límit de temps i passa valors entre tasques.

## Inicia una tasca i espera-la

[`async.spawn`] inicia una funció com a tasca i retorna a l'instant. `task:wait` espera que la tasca acabi i retorna el que ha retornat la funció:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Executa diverses funcions juntes

[`async.all`] executa les seves funcions al mateix temps, i retorna els seus resultats en l'ordre de les funcions. Si una d'elles llança un error, les altres es cancel·len i l'error es llança:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] també espera totes, però mai no llança errors. Dona un resultat per a cada funció, així el programa pot decidir què fer amb els fracassos.

## Fixa un límit de temps

[`async.timeout`] executa una funció amb un límit en segons. Quan el límit passa primer, retorna `nil`, un missatge i el codi `timeout`. Tot el que la funció ha iniciat es cancel·la:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Passa valors entre tasques

[`async.channel`] és una cua entre tasques. Un productor envia valors, i un consumidor els rep en ordre. `channel:close` diu al consumidor que no arribaran més valors. `channel:receive` aleshores retorna `nil` amb el codi `closed`:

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

## Espera un grup de tasques

[`async.group`] executa una funció que inicia tasques amb `g:spawn`. El grup retorna quan totes les seves tasques han acabat. Fes-lo servir quan les tasques formen part d'una mateixa feina i han d'acabar totes abans que la feina acabi:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## Què pot sortir malament

- `cannot wait inside a for iterator` (`E0220`): una tasca espera dins de l'iterador d'un `for` genèric. Lua 5.1 no pot pausar-hi. Crida l'iterador a mà, en un bucle `while`.
- Una tasca que llança un error i que ningú espera imprimeix el seu error a stderr. Espera les tasques que importen.
- Una tasca que no acaba mai manté el programa en execució. Dona-li un [`async.timeout`] o una manera d'aturar-la.

## Vegeu també

- [Fes servir una base de dades](database.md): compartir una base de dades entre tasques.
- [Executa altres programes](processes.md): esperar programes que s'executen al mateix temps.
