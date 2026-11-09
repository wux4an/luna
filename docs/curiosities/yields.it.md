---
title: Attese attraverso pcall
order: 40
---

# Attese attraverso pcall

Lua 5.1 non può mettere in pausa una coroutine dentro `pcall`. Il motivo è che `pcall` è una funzione C, e una chiamata C non può essere sospesa. Luna cambia questo. Il suo runtime sostituisce `pcall`, `xpcall`, `coroutine.resume` e `coroutine.wrap`, così una pausa passa attraverso di loro. Puoi chiamare `pcall` attorno a codice che attende, e l'attesa funziona.

L'effetto è visibile nelle coroutine semplici. Uno yield dentro `pcall` passa verso chi ha chiamato, e il valore inviato torna come risultato dello yield:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Perché esiste la sostituzione

[`@std.async`] attende facendo uno yield. Il suo yield porta un contrassegno che lo scheduler riconosce. Molte librerie avvolgono una chiamata in `pcall` per catturare gli errori: un gestore web, un ciclo di ripetizione, un passo di pulizia. Se un `pcall` fermasse lo yield, ogni attesa dentro una funzione del genere fallirebbe. Un programma dovrebbe allora sapere, a ogni chiamata, se un `pcall` si trova tra essa e lo scheduler.

Far passare lo yield attraverso `pcall` elimina questa domanda. Una funzione che attende può essere chiamata da qualsiasi punto, come descrive [Concorrenza](../concepts/async.md).

## Che cosa viene sostituito

Le sostituzioni si comportano come gli originali per tutto tranne che per gli yield. Gli errori vengono catturati come prima, e i risultati sono gli stessi.

Il limite che resta è quello di Lua stesso: un iteratore chiamato da un ciclo `for`, e un metametodo, vengono chiamati dal C. Lì un'attesa non può passare, e luna segnala quell'errore invece di bloccarsi.

Vedi anche: [Coroutine](../tour/coroutines.md) per le basi degli yield, e [Concorrenza](../concepts/async.md) per i task costruiti su di essi.
