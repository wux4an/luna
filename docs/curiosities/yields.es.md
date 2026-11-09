---
title: Esperas a través de pcall
order: 40
---

# Esperas a través de pcall

Lua 5.1 no puede pausar una corrutina dentro de `pcall`. La razón es que `pcall` es una función de C, y una llamada de C no puede suspenderse. Luna lo cambia. Su runtime reemplaza `pcall`, `xpcall`, `coroutine.resume` y `coroutine.wrap`, para que una pausa las atraviese. Puedes llamar a `pcall` alrededor de código que espera, y la espera funciona.

El efecto se ve en las corrutinas normales. Un yield dentro de `pcall` sale hacia quien llamó, y el valor enviado de vuelta llega como resultado del yield:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Por qué existe el reemplazo

[`@std.async`] espera cediendo el control con un yield. Su yield lleva una marca que el planificador reconoce. Muchas bibliotecas envuelven una llamada en `pcall` para capturar errores: un manejador web, un bucle de reintentos, un paso de limpieza. Si un `pcall` detuviera el yield, cada espera dentro de esa función fallaría. Un programa tendría que saber, en cada llamada, si algún `pcall` se interpone entre ella y el planificador.

Dejar que el yield atraviese `pcall` elimina esa pregunta. Una función que espera puede llamarse desde cualquier lugar, como describe [Concurrencia](../concepts/async.md).

## Qué se reemplaza

Los reemplazos se comportan como los originales en todo lo que no sea un yield. Los errores se capturan igual que antes, y los resultados son los mismos.

El límite que queda es el de Lua mismo: un iterador llamado por un bucle `for`, y un metamétodo, se llaman desde C. Una espera allí no puede atravesar, y luna informa de ese error en lugar de quedarse colgado.

Consulta también: [Corrutinas](../tour/coroutines.md) para lo básico de los yields, y [Concurrencia](../concepts/async.md) para las tareas construidas sobre ellos.
