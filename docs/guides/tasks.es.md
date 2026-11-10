---
title: Ejecutar cosas al mismo tiempo
order: 180
---

# Ejecutar cosas al mismo tiempo

[`@std.async`] ejecuta funciones como tareas. Una tarea se ejecuta mientras el código que la inició espera, así que un programa puede esperar varias llamadas de red o temporizadores a la vez. La espera es explícita: una llamada como [`async.sleep`] o `task:wait` deja que las otras tareas se ejecuten. Esta guía inicia una tarea, ejecuta varias funciones juntas, pone un límite de tiempo y pasa valores entre tareas.

## Iniciar una tarea y esperarla

[`async.spawn`] inicia una función como tarea y devuelve el control de inmediato. `task:wait` espera a que la tarea termine y devuelve lo que devolvió la función:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Ejecutar varias funciones juntas

[`async.all`] ejecuta sus funciones al mismo tiempo, y devuelve sus resultados en el orden de las funciones. Si una de ellas lanza un error, las demás se cancelan y el error se lanza:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] también espera a todas, pero nunca lanza un error. Da un resultado por cada función, así que el programa decide qué hacer con los fallos.

## Poner un límite de tiempo

[`async.timeout`] ejecuta una función con un límite en segundos. Cuando el límite pasa primero, devuelve `nil`, un mensaje y el código `timeout`. Todo lo que la función inició se cancela:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Pasar valores entre tareas

[`async.channel`] es una cola entre tareas. Un productor envía valores, y un consumidor los recibe en orden. `channel:close` le indica al consumidor que no llegan más valores. Después, `channel:receive` devuelve `nil` con el código `closed`:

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

## Esperar a un grupo de tareas

[`async.group`] ejecuta una función que inicia tareas con `g:spawn`. El grupo vuelve cuando todas sus tareas han terminado. Úsalo cuando las tareas pertenecen a un mismo trabajo y todas deben acabar antes de que el trabajo termine:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## Qué puede salir mal

- `cannot wait inside a for iterator` (`E0220`): una tarea espera dentro del iterador de un `for` genérico. Lua 5.1 no puede pausar ahí. Llama al iterador a mano, en un bucle `while`.
- Una tarea que lanza un error y que nadie espera imprime su error en stderr. Espera las tareas que importan.
- Una tarea que nunca termina mantiene el programa en marcha. Pon un [`async.timeout`] o una forma de detenerla.

## Ver también

- [Usar una base de datos](database.md): compartir una base de datos entre tareas.
- [Ejecutar otros programas](processes.md): esperar a programas que se ejecutan al mismo tiempo.
