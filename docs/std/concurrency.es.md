---
title: Concurrencia
order: 60
---

# Concurrencia

Estos módulos ejecutan trabajo al mismo tiempo. Luna tiene un solo bucle de eventos. Una tarea espera al bucle, y el bucle ejecuta las otras tareas mientras espera.

| Módulo | Para qué sirve |
|---|---|
| [`@std.async`] | Tareas, grupos, canales, límites de tiempo, semáforos y cancelación. |
| [`@std.signal`] | Manejadores de las señales que el sistema envía a un programa. |

Una espera ocurre solo en una llamada que espera, como [`async.sleep`] o `task:wait`. Un bucle que no espera no deja que se ejecuten otras tareas.

## Ver también

- [Ejecuta cosas al mismo tiempo](../guides/tasks.md): tareas en la práctica.
- [Ejecuta otros programas](../guides/processes.md): esperar a programas.
