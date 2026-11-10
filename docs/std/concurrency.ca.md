---
title: Concurrència
order: 60
---

# Concurrència

Aquests mòduls executen feines al mateix temps. Luna té un sol bucle d'esdeveniments. Una tasca espera el bucle, i el bucle executa les altres tasques mentre espera.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.async`] | Tasques, grups, canals, límit de temps, semàfors i cancel·lació. |
| [`@std.signal`] | Gestors dels senyals que el sistema envia a un programa. |

Una espera només passa en una crida que espera, com [`async.sleep`] o `task:wait`. Un bucle que no espera no deixa executar altres tasques.

## Vegeu també

- [Executar coses al mateix temps](../guides/tasks.md): tasques a la pràctica.
- [Executar altres programes](../guides/processes.md): esperar programes.
