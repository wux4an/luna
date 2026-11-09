---
title: Concorrência
order: 60
---

# Concorrência

Estes módulos rodam trabalhos ao mesmo tempo. O luna tem um único laço de eventos. Uma tarefa espera pelo laço, e o laço roda as outras tarefas enquanto espera.

| Módulo | Para que serve |
|---|---|
| [`@std.async`] | Tarefas, grupos, canais, tempos limite, semáforos e cancelamento. |
| [`@std.signal`] | Manipuladores dos sinais que o sistema envia a um programa. |

Uma espera acontece só em uma chamada que espera, como [`async.sleep`] ou `task:wait`. Um laço que não espera não deixa as outras tarefas rodarem.

## Veja também

- [Rode coisas ao mesmo tempo](../guides/tasks.md): tarefas na prática.
- [Rode outros programas](../guides/processes.md): esperar por programas.
