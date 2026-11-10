---
title: Eseguire più cose insieme
order: 180
---

# Eseguire più cose insieme

[`@std.async`] esegue funzioni come task. Un task gira mentre il codice che l'ha avviato attende, quindi un programma può attendere più chiamate di rete o timer nello stesso momento. L'attesa è esplicita: una chiamata come [`async.sleep`] o `task:wait` lascia girare gli altri task. Questa guida avvia un task, esegue più funzioni insieme, imposta un limite di tempo e passa valori tra i task.

## Avviare un task e attenderlo

[`async.spawn`] avvia una funzione come task e restituisce subito il controllo. `task:wait` attende la fine del task e restituisce ciò che la funzione ha restituito:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Eseguire più funzioni insieme

[`async.all`] esegue le sue funzioni nello stesso momento, e restituisce i loro risultati nell'ordine delle funzioni. Se una di loro solleva un errore, le altre vengono annullate e l'errore viene sollevato:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] attende anch'essa tutte le funzioni, ma non genera mai un errore. Dà un esito per ogni funzione, così il programma può decidere cosa fare dei fallimenti.

## Impostare un limite di tempo

[`async.timeout`] esegue una funzione con un limite in secondi. Quando il limite scade per primo, restituisce `nil`, un messaggio e il codice `timeout`. Tutto ciò che la funzione ha avviato viene annullato:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Passare valori tra i task

[`async.channel`] è una coda tra task. Un produttore invia valori, e un consumatore li riceve nell'ordine. `channel:close` dice al consumatore che non arrivano altri valori. `channel:receive` restituisce allora `nil` con il codice `closed`:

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

## Attendere un gruppo di task

[`async.group`] esegue una funzione che avvia task con `g:spawn`. Il gruppo torna quando tutti i suoi task sono terminati. Usalo quando i task appartengono a un unico lavoro e devono tutti finire prima che il lavoro termini:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## Cosa può andare storto

- `cannot wait inside a for iterator` (`E0220`): un task attende dentro l'iteratore di un `for` generico. Lua 5.1 non può sospendersi lì. Chiama l'iteratore a mano, in un ciclo `while`.
- Un task che solleva un errore e che nessuno attende stampa il suo errore su stderr. Attendi i task che contano.
- Un task che non finisce mai tiene in vita il programma. Dagli un [`async.timeout`] o un modo per fermarlo.

## Vedi anche

- [Usare un database](database.md): condividere un database tra task.
- [Eseguire altri programmi](processes.md): attendere programmi che girano nello stesso momento.
