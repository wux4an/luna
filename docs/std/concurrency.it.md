---
title: Concorrenza
order: 60
---

# Concorrenza

Questi moduli eseguono lavori nello stesso momento. Luna ha un solo event loop. Un task attende il loop, e il loop esegue gli altri task mentre aspetta.

| Modulo | A cosa serve |
|---|---|
| [`@std.async`] | Task, gruppi, canali, timeout, semafori e cancellazione. |
| [`@std.signal`] | Handler dei segnali che il sistema invia a un programma. |

Un'attesa avviene solo in una chiamata che attende, come [`async.sleep`] o `task:wait`. Un ciclo che non attende non lascia girare gli altri task.

## Vedi anche

- [Esegui cose nello stesso momento](../guides/tasks.md): i task in pratica.
- [Esegui altri programmi](../guides/processes.md): attendere i programmi.
