---
title: Usar luna dentro de LÖVE, Cuberite y otros motores
order: 6
---

# Usar luna dentro de LÖVE, Cuberite y otros motores

Algunos programas llevan su propio Lua: LÖVE, Cuberite, los mods de juegos. Sus scripts no pueden ejecutar luna, así que les falta [`@std`]: ni JSON, ni SQLite, ni HTTP. La **simbiosis** lo arregla. Luna corre junto al motor como un proceso aparte, el *host*, y los scripts del motor llegan a él con un pequeño archivo Lua, el SDK. `luna bridge` hace las dos cosas.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local json = luna.std.json
print(json.encode({ ok = true }))   --> {"ok":true}
```

El motor conserva su Lua. Solo cruzan las llamadas: `luna.std.json.encode(x)` se ejecuta en luna y su resultado vuelve.

## Preparar el proyecto de un motor

En el directorio del proyecto del motor:

```sh
luna bridge init             # or: luna bridge init path/to/project
```

Escribe `luna/init.lua` (el SDK), una tabla `[bridge]` en `Luna.toml` (el archivo se crea si falta) y el directorio `bridge/` para tus módulos del lado de luna. Nunca se sobrescribe nada. Luna no conoce ningún motor: el comando es el mismo para cualquier programa que incruste Lua. Lo que un motor concreto necesita viene como **paquete de bridge** (véase abajo). Las claves de `[bridge]` son `std` (módulos de `@std` extra para `bundle`) y `modules` (el directorio de los módulos del lado de luna, `bridge/` por defecto).

El SDK es un archivo de Lua básico. Usa solo `io`, `os`, `string`, `table` y `math`, y corre en Lua 5.1 a 5.4 y LuaJIT.

## Ejecutar el host

```sh
luna bridge serve              # in the foreground
luna bridge serve --detach     # in the background; the log is in the host's directory
luna bridge serve --dev        # reload the luna-side modules when they change, log every call
```

Casi nunca lo arrancas a mano. Por defecto el SDK arranca el host solo en la primera llamada (`luna.config{server = "auto"}`), y un segundo `serve` del mismo proyecto encuentra el primero y termina con 0. El host es un proceso por aplicación, sea cual sea el número de estados Lua del motor: cada uno es un cliente con su propio sandbox del lado de luna. Un host separado se va 10 segundos después de su último cliente.

El host habla con el motor por tuberías con nombre, en un directorio que solo tu usuario puede leer (`$XDG_RUNTIME_DIR`, o la caché de luna). Un token incorrecto se descarta sin respuesta.

## El SDK

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")

luna.config{ server = "auto", luna = "/usr/local/bin/luna", timeout = 10 }
```

`luna.config` es opcional y va antes de la primera llamada. `server = "attach"` espera un host que ya corre, `luna` es la ruta de luna cuando no está en el `PATH`, y `timeout` va en segundos.

`luna.config{ sleep = fn }` le da al SDK el sleep propio del motor, una función de segundos que espera sin usar la CPU (`love.timer.sleep` en LÖVE; el `engine.lua` de un paquete puede fijarla). El SDK espera mientras arranca el host y mientras espera una respuesta, y usa el sleep del motor en todos los sistemas. Sin él, POSIX usa el `sleep` del sistema; Windows no tiene nada con lo que un Lua puro pueda esperar (los sleeps de `cmd` son de segundos enteros, y lanzar un proceso en cada tic haría parpadear una consola en un programa con ventana), así que el SDK lee el reloj hasta que pasa el tiempo: mantiene un núcleo ocupado mientras espera. Un motor en Windows debería dar un `sleep`.

**Llamar a un módulo de @std.** `luna.std.<módulo>.<función>(…)` es un proxy perezoso: la primera llamada conecta.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
print(luna.std.json.encode({ 1, 2, 3 }))
print(luna.std.text.trim("  hi  "))
```

**Usar `require`.** Tras `luna.setup()`, el `require` del motor conoce `@std`:

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
luna.setup()
local json = require("@std.json")
local data = json.decode('{"x": 1}')
```

**Handles.** Un valor que no se puede copiar (una conexión, un objeto con métodos) se queda en luna. El motor recibe un handle cuyos métodos son llamadas:

```lua no-run
# ---@diagnostic disable: undefined-global
local db = luna.std.sqlite.open("save.db")
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
local rows = db:all("SELECT * FROM scores")     -- a list of tables, by value
db:close()                                       -- or luna.release(db)
```

Los campos no se proxifican: `db.path` no es un campo de la conexión, solo cruzan las llamadas. Donde el Lua del motor tiene `__gc` en las tablas, un handle que ya no se usa se libera solo.

**Errores.** Cruzan como en [`@std`]. Una función que devuelve `nil, mensaje, código` devuelve lo mismo en el motor. Un error lanzado en luna se lanza en el motor, con el mensaje de luna y `[luna]` delante.

```lua no-run
# ---@diagnostic disable: undefined-global
local text, message, code = luna.std.fs.read("missing.txt")
-- nil   "…"   "not_found"
local ok, err = pcall(luna.std.json.decode, "{")   -- err starts with "[luna] "
```

**Tu código del lado de luna.** Los archivos del directorio `bridge/` son módulos que carga el host. `bridge/scores.lua` con una función `top` se llama con `luna.call`:

```lua no-run
# ---@diagnostic disable: undefined-global
local best = luna.call("scores.top", 10)
```

`luna.run(código, …)` ejecuta un fragmento de Lua en el box del cliente, con `@std` disponible, y devuelve lo que devuelva.

**Sin bloquear el frame.** `luna.async(destino, …)` inicia una llamada y devuelve un job al instante. `luna.update()` lee las respuestas que están listas y atiende las funciones del motor que luna llamó: ponlo en el bucle de frames.

```lua no-run
# ---@diagnostic disable: undefined-global
local job = luna.async("scores.top", 10)

function love.update(dt)
  luna.update()
  if job and job:done() then
    local best = job:result()
    job = nil
  end
end
```

**Dejar que luna llame al motor.** `luna.expose(nombre, fn)` ofrece una función del motor. El código del lado de luna, en `bridge/` o en `luna.run`, la llama con `@std.bridge`:

```lua no-run
# ---@diagnostic disable: undefined-global
-- in the engine
luna.expose("player_pos", function(id) return player.x, player.y end)

-- in bridge/radar.lua, on the luna side
local bridge = require("@std.bridge")

local function nearby(id)
  local x, y = bridge.engine.player_pos(id)
  return x, y
end
```

La llamada espera la respuesta del motor, y el motor responde mientras espera en una llamada o en `luna.update()`. Fuera de un host de bridge, `bridge.engine.x()` lanza "not in a bridge".

**Salir.** `luna.close()` se despide del host. Hazlo cuando termine el juego.

## Paquetes de bridge

Un motor tiene una API que el código del lado de luna puede querer llamar (la ventana de LÖVE, la posición de un jugador de Cuberite). Eso no está en luna: es un **paquete de bridge**, una librería de luna con dos lados.

- El **lado de luna** es un módulo normal (`require("love_bridge")` en `bridge/*.lua`) con anotaciones de lo que ofrece el motor, para que el editor lo complete.
- El **lado del motor** es un archivo de Lua básico, `<módulo>/engine.lua`, que llama a `luna.expose` con la API del motor. El motor lo carga con `luna.use`.

Instala un paquete con `luna bridge add` y carga su lado del motor en los scripts del motor con `luna.use("<paquete>/<módulo>")`:

```sh
luna bridge add github.com/lunaboxhq/love_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local love_bridge = luna.use("github.com/lunaboxhq/love_bridge/love_bridge")
love_bridge.install(love)   -- what that package defines; here, offers love's functions to luna
```

`luna.use` lee `.luna/deps/…/<módulo>/engine.lua` en el proyecto, donde `luna bridge add` puso el paquete. Ejecuta el archivo una vez, con el SDK como su `...`, y devuelve lo que el archivo devuelve. Rechaza nombres con `..`. Si el paquete no está, dice que ejecutes `luna bridge add`.

Para escribir un paquete, haz una librería de luna (`luna init`, `[package]` en `Luna.toml`) con `src/<módulo>.lua` para el lado de luna y `src/<módulo>/engine.lua` para el lado del motor:

```lua no-run
# ---@diagnostic disable: undefined-global
-- src/mygame_bridge/engine.lua: runs in the engine
local luna = ...
return {
  install = function(game)
    luna.expose("game.score", function() return game.score end)
  end,
}
```

```lua no-run
# ---@diagnostic disable: undefined-global
-- src/mygame_bridge.lua: runs in luna
local bridge = require("@std.bridge")
local M = {}
---@return integer
function M.score() return bridge.engine.game.score() end
return M
```

Los dos primeros paquetes son `github.com/lunaboxhq/love_bridge` y `github.com/lunaboxhq/cuberite_bridge`, cada uno probado con el motor real en su propio repositorio.

### Ejemplo: LÖVE

```sh
luna bridge init
luna bridge add github.com/lunaboxhq/love_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
-- main.lua
local luna = require("luna")
local score_job

function love.load()
  luna.use("github.com/lunaboxhq/love_bridge/love_bridge").install(love)
  luna.setup()
  local db = luna.std.sqlite.open(love.filesystem.getSaveDirectory() .. "/save.db")
  db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
  db:close()
end

function love.update(dt)
  luna.update()
  if score_job and score_job:done() then
    print(luna.std.json.encode(score_job:result()))
    score_job = nil
  end
end

function love.keypressed(key)
  if key == "s" then score_job = luna.async("scores.top", 10) end
end

function love.quit() luna.close() end
```

En `bridge/*.lua`, `local love = require("love_bridge")` da al editor los nombres de las funciones que ofrece el paquete.

### Ejemplo: Cuberite

```sh
luna bridge init
luna bridge add github.com/lunaboxhq/cuberite_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
-- Plugin's main.lua
local luna

function Initialize(Plugin)
  luna = require("luna")
  luna.use("github.com/lunaboxhq/cuberite_bridge/cuberite_bridge").install()
  cPluginManager.AddHook(cPluginManager.HOOK_TICK, function() luna.update() end)
  cPluginManager.AddHook(cPluginManager.HOOK_CHAT, function(player, message)
    luna.async("chat.record", player:GetName(), message)
  end)
  return true
end

function OnDisable() if luna then luna.close() end end
```

Del lado de luna, `bridge/chat.lua` puede guardar el mensaje en SQLite, llamar a una API HTTP y responder con el `require("cuberite_bridge")` del paquete.

## Valores que cruzan

- **Copiados:** nil, booleanos, números, cadenas y tablas de ellos. Una tabla es un árbol: sin ciclos ni metatablas. El SDK no tiene tipo int64: un int64 de luna llega como una tabla `luna.int64` con sus dígitos en `value` (`tostring` los da), y enviarlo de vuelta da a luna un int64. Una tabla de datos con una clave `__luna` propia es dato, nunca un handle.
- **Handles:** los userdata, las tablas con una metatabla que actúa (`__index`, `__call`…) y las funciones de luna se quedan en luna y llegan al motor como un handle.
- **Funciones que van a luna** se vuelven callbacks que luna llama mientras el motor espera. Viven hasta `luna.close()`.
- Una constante de un módulo (`luna.std.math.pi`) no se puede leer, porque solo cruzan las llamadas.

## Distribuirlo

```sh
luna bridge bundle -t linux/amd64
```

`bundle` construye el host como un binario independiente en `luna/bin/luna-<so>-<arq>`, con solo los módulos de `@std` que usan los scripts (los encuentra por `luna.std.<nombre>` y por `require("@std.<nombre>")` literal, más `[bridge] std`) y tus módulos del lado de luna. El arranque automático del SDK prefiere ese binario, así que los jugadores no necesitan luna instalado.

Las llamadas que el análisis no ve (`luna.std[nombre]` con un nombre calculado) fallan en un bundle con `@std.<nombre> is not in this host`: lista el módulo en `Luna.toml` y vuelve a hacer el bundle.

```toml
[bridge]
std = ["semver", "text"]
```

`luna bridge add <paquete>…` es `luna add` sobre el proyecto del bridge: paquetes de bridge y cualquier otra librería de luna.

## Límites

- Solo Linux por ahora. Las tuberías son FIFOs de Unix; Windows y macOS llegarán con sus targets.
- El motor necesita `os` e `io`. Los motores que los quitan (mods en sandbox) no están soportados, y `require("luna")` lo dice.
- Los campos de un handle no se proxifican. Solo los métodos.
- Un cliente que muere sin `luna.close()` se detecta en un segundo (el host comprueba su proceso) y sus handles se liberan. Si el host muere, la siguiente llamada lanza `[luna] the host is gone`; con `server = "auto"` la llamada posterior arranca un host de nuevo. Un handle de una conexión cerrada lanza `handle of a closed connection`.
- El SDK encuentra el proyecto por donde está `luna/init.lua` (mover el proyecto no importa), y luego por el directorio que escribió `init`. Un proyecto al que se llega por un enlace simbólico necesita `luna.config{ root = <ruta real> }`.
- `--dev` no vigila dentro de un binario empaquetado: sus módulos están incrustados.
- Cada llamada cruza una tubería. Haz llamadas gruesas (una llamada que hace el trabajo, no una por elemento) y usa `luna.async` en un bucle de frames.
- Los mensajes miden como máximo 16 MiB.

El diseño y sus decisiones están en `internals/specs/luna-bridge.md`.
