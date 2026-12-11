---
title: Fer servir luna dins de LÖVE, Cuberite i altres motors
order: 6
---

# Fer servir luna dins de LÖVE, Cuberite i altres motors

Alguns programes porten el seu propi Lua: LÖVE, Cuberite, els mods de jocs. Els seus scripts no poden executar luna, així que els falta [`@std`]: ni JSON, ni SQLite, ni HTTP. La **simbiosi** ho arregla. Luna corre al costat del motor com un procés a part, el *host*, i els scripts del motor hi arriben amb un petit fitxer Lua, l'SDK. `luna bridge` fa les dues coses.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local json = luna.std.json
print(json.encode({ ok = true }))   --> {"ok":true}
```

El motor conserva el seu Lua. Només creuen les crides: `luna.std.json.encode(x)` s'executa a luna i el resultat torna.

## Preparar el projecte d'un motor

Al directori del projecte del motor:

```sh
luna bridge init             # or: luna bridge init path/to/project
```

Escriu `luna/init.lua` (l'SDK), una taula `[bridge]` a `Luna.toml` (el fitxer es crea si falta) i el directori `bridge/` per als teus mòduls del costat de luna. Mai no se sobreescriu res. Luna no coneix cap motor: l'ordre és la mateixa per a qualsevol programa que incrusti Lua. Allò que necessita un motor concret arriba com a **paquet de bridge** (vegeu avall). Les claus de `[bridge]` són `std` (mòduls de `@std` extra per a `bundle`) i `modules` (el directori dels mòduls del costat de luna, `bridge/` per defecte).

L'SDK és un sol fitxer de Lua bàsic. Només fa servir `io`, `os`, `string`, `table` i `math`, i corre en Lua 5.1 a 5.4 i LuaJIT.

## Executar el host

```sh
luna bridge serve              # in the foreground
luna bridge serve --detach     # in the background; the log is in the host's directory
luna bridge serve --dev        # reload the luna-side modules when they change, log every call
```

Rarament l'inicies a mà. Per defecte l'SDK inicia el host sol a la primera crida (`luna.config{server = "auto"}`), i un segon `serve` del mateix projecte troba el primer i surt amb 0. El host és un procés per aplicació, sigui quin sigui el nombre d'estats Lua del motor: cadascun és un client amb el seu propi sandbox del costat de luna. Un host deslligat se'n va 10 segons després de l'últim client.

El host parla amb el motor per canonades amb nom, en un directori que només el teu usuari pot llegir (`$XDG_RUNTIME_DIR`, o la memòria cau de luna). Un token incorrecte es descarta sense resposta.

## L'SDK

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")

luna.config{ server = "auto", luna = "/usr/local/bin/luna", timeout = 10 }
```

`luna.config` és opcional i va abans de la primera crida. `server = "attach"` espera un host que ja corre, `luna` és la ruta de luna quan no és al `PATH`, i `timeout` és en segons.

`luna.config{ sleep = fn }` dona a l'SDK el sleep propi del motor, una funció de segons que espera sense usar la CPU (`love.timer.sleep` a LÖVE; l'`engine.lua` d'un paquet pot fixar-la). L'SDK espera mentre arrenca l'amfitrió i mentre espera una resposta, i fa servir el sleep del motor a tots els sistemes. Sense, POSIX fa servir el `sleep` del sistema; Windows no té res amb què un Lua pur pugui esperar (els sleeps de `cmd` són de segons sencers, i llançar un procés a cada tic faria parpellejar una consola en un programa amb finestra), així que l'SDK llegeix el rellotge fins que passa el temps: manté un nucli ocupat mentre espera. Un motor a Windows hauria de donar un `sleep`.

**Cridar un mòdul de @std.** `luna.std.<mòdul>.<funció>(…)` és un proxy mandrós: la primera crida connecta.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
print(luna.std.json.encode({ 1, 2, 3 }))
print(luna.std.text.trim("  hi  "))
```

**Fer servir `require`.** Després de `luna.setup()`, el `require` del motor coneix `@std`:

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
luna.setup()
local json = require("@std.json")
local data = json.decode('{"x": 1}')
```

**Handles.** Un valor que no es pot copiar (una connexió, un objecte amb mètodes) es queda a luna. El motor rep un handle els mètodes del qual són crides:

```lua no-run
# ---@diagnostic disable: undefined-global
local db = luna.std.sqlite.open("save.db")
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
local rows = db:all("SELECT * FROM scores")     -- a list of tables, by value
db:close()                                       -- or luna.release(db)
```

Els camps no es proxifiquen: `db.path` no és un camp de la connexió, només creuen les crides. On el Lua del motor té `__gc` a les taules, un handle que ja no es fa servir s'allibera sol.

**Errors.** Creuen com a [`@std`]. Una funció que retorna `nil, missatge, codi` retorna el mateix al motor. Un error llançat a luna es llança al motor, amb el missatge de luna precedit de `[luna]`.

```lua no-run
# ---@diagnostic disable: undefined-global
local text, message, code = luna.std.fs.read("missing.txt")
-- nil   "…"   "not_found"
local ok, err = pcall(luna.std.json.decode, "{")   -- err starts with "[luna] "
```

**El teu codi del costat de luna.** Els fitxers del directori `bridge/` són mòduls que el host carrega. `bridge/scores.lua` amb una funció `top` es crida amb `luna.call`:

```lua no-run
# ---@diagnostic disable: undefined-global
local best = luna.call("scores.top", 10)
```

`luna.run(codi, …)` executa un tros de Lua al box del client, amb `@std` disponible, i retorna el que retorni.

**Sense bloquejar el frame.** `luna.async(destí, …)` inicia una crida i retorna un job a l'instant. `luna.update()` llegeix les respostes que són a punt i atén les funcions del motor que luna ha cridat: posa'l al bucle de frames.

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

**Deixar que luna cridi el motor.** `luna.expose(nom, fn)` ofereix una funció del motor. El codi del costat de luna, a `bridge/` o a `luna.run`, la crida amb `@std.bridge`:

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

La crida espera la resposta del motor, i el motor respon mentre espera en una crida o a `luna.update()`. Fora d'un host de bridge, `bridge.engine.x()` llança "not in a bridge".

**Sortir.** `luna.close()` s'acomiada del host. Fes-ho quan acabi el joc.

## Paquets de bridge

Un motor té una API que el codi del costat de luna pot voler cridar (la finestra de LÖVE, la posició d'un jugador de Cuberite). No és a luna: és un **paquet de bridge**, una llibreria de luna amb dos costats.

- El **costat de luna** és un mòdul normal (`require("love_bridge")` a `bridge/*.lua`) amb anotacions del que ofereix el motor, perquè l'editor el completi.
- El **costat del motor** és un fitxer de Lua bàsic, `<mòdul>/engine.lua`, que crida `luna.expose` amb l'API del motor. El motor el carrega amb `luna.use`.

Instal·la un paquet amb `luna bridge add` i carrega el seu costat del motor als scripts del motor amb `luna.use("<paquet>/<mòdul>")`:

```sh
luna bridge add github.com/lunaboxhq/love_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local love_bridge = luna.use("github.com/lunaboxhq/love_bridge/love_bridge")
love_bridge.install(love)   -- what that package defines; here, offers love's functions to luna
```

`luna.use` llegeix `.luna/deps/…/<mòdul>/engine.lua` al projecte, on `luna bridge add` ha posat el paquet. Executa el fitxer una vegada, amb l'SDK com a `...`, i retorna el que retorna el fitxer. Rebutja noms amb `..`. Si el paquet no hi és, diu que executis `luna bridge add`.

Per escriure un paquet, fes una llibreria de luna (`luna init`, `[package]` a `Luna.toml`) amb `src/<mòdul>.lua` per al costat de luna i `src/<mòdul>/engine.lua` per al costat del motor:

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

Els dos primers paquets són `github.com/lunaboxhq/love_bridge` i `github.com/lunaboxhq/cuberite_bridge`, cadascun provat amb el motor real al seu propi repositori.

### Exemple: LÖVE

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

A `bridge/*.lua`, `local love = require("love_bridge")` dona a l'editor els noms de les funcions que ofereix el paquet.

### Exemple: Cuberite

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

Al costat de luna, `bridge/chat.lua` pot desar el missatge a SQLite, cridar una API HTTP i respondre amb el `require("cuberite_bridge")` del paquet.

## Valors que creuen

- **Copiats:** nil, booleans, nombres, cadenes i taules d'aquests. Una taula és un arbre: sense cicles ni metataules. L'SDK no té tipus int64: un int64 de luna arriba com una taula `luna.int64` amb els dígits a `value` (`tostring` els dona), i tornar-lo a enviar dona a luna un int64. Una taula de dades amb una clau `__luna` pròpia és dada, mai un handle.
- **Handles:** els userdata, les taules amb una metataula que actua (`__index`, `__call`…) i les funcions de luna es queden a luna i arriben al motor com un handle.
- **Funcions que van a luna** esdevenen callbacks que luna crida mentre el motor espera. Viuen fins a `luna.close()`.
- Una constant d'un mòdul (`luna.std.math.pi`) no es pot llegir, perquè només creuen les crides.

## Distribuir-lo

```sh
luna bridge bundle -t linux/amd64
```

`bundle` construeix el host com un binari independent a `luna/bin/luna-<so>-<arq>`, només amb els mòduls de `@std` que fan servir els scripts (els troba per `luna.std.<nom>` i per `require("@std.<nom>")` literal, més `[bridge] std`) i els teus mòduls del costat de luna. L'arrencada automàtica de l'SDK prefereix aquest binari, així que els jugadors no necessiten luna instal·lat.

Les crides que l'anàlisi no veu (`luna.std[nom]` amb un nom calculat) fallen en un bundle amb `@std.<nom> is not in this host`: llista el mòdul a `Luna.toml` i torna a fer el bundle.

```toml
[bridge]
std = ["semver", "text"]
```

`luna bridge add <paquet>…` és `luna add` sobre el projecte del bridge: paquets de bridge i qualsevol altra llibreria de luna.

## Límits

- Només Linux per ara. Les canonades són FIFOs d'Unix; Windows i macOS vindran amb els seus targets.
- El motor necessita `os` i `io`. Els motors que els treuen (mods en sandbox) no estan suportats, i `require("luna")` ho diu.
- Els camps d'un handle no es proxifiquen. Només els mètodes.
- Un client que mor sense `luna.close()` es detecta en un segon (el host comprova el seu procés) i els seus handles s'alliberen. Si el host mor, la crida següent llança `[luna] the host is gone`; amb `server = "auto"` la crida posterior torna a arrencar un host. Un handle d'una connexió tancada llança `handle of a closed connection`.
- L'SDK troba el projecte per on és `luna/init.lua` (moure el projecte no importa), i després pel directori que va escriure `init`. Un projecte al qual s'arriba per un enllaç simbòlic necessita `luna.config{ root = <ruta real> }`.
- `--dev` no vigila dins d'un binari empaquetat: els seus mòduls són incrustats.
- Cada crida creua una canonada. Fes crides gruixudes (una crida que fa la feina, no una per element) i fes servir `luna.async` en un bucle de frames.
- Els missatges fan com a màxim 16 MiB.

El disseny i les seves decisions són a `internals/specs/luna-bridge.md`.
