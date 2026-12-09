---
title: Usare luna dentro LÖVE, Cuberite e altri motori
order: 6
---

# Usare luna dentro LÖVE, Cuberite e altri motori

Alcuni programmi portano il proprio Lua: LÖVE, Cuberite, le mod dei giochi. I loro script non possono eseguire luna, quindi mancano di [`@std`]: niente JSON, niente SQLite, niente HTTP. La **simbiosi** risolve il problema. Luna gira accanto al motore come processo separato, l'*host*, e gli script del motore lo raggiungono con un piccolo file Lua, l'SDK. `luna bridge` fa entrambe le cose.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local json = luna.std.json
print(json.encode({ ok = true }))   --> {"ok":true}
```

Il motore mantiene il suo Lua. Attraversano solo le chiamate: `luna.std.json.encode(x)` gira in luna e il risultato torna indietro.

## Preparare il progetto di un motore

Nella directory del progetto del motore:

```sh
luna bridge init             # or: luna bridge init path/to/project
```

Scrive `luna/init.lua` (l'SDK), una tabella `[bridge]` in `Luna.toml` (il file viene creato se manca) e la directory `bridge/` per i tuoi moduli lato luna. Non si sovrascrive mai nulla. Luna non conosce alcun motore: il comando è lo stesso per qualsiasi programma che incorpora Lua. Ciò che serve a un motore specifico arriva come **pacchetto di bridge** (vedi sotto). Le chiavi di `[bridge]` sono `std` (moduli `@std` extra per `bundle`) e `modules` (la directory dei moduli lato luna, `bridge/` per default).

L'SDK è un solo file di Lua di base. Usa solo `io`, `os`, `string`, `table` e `math`, e gira su Lua 5.1 fino a 5.4 e LuaJIT.

## Eseguire l'host

```sh
luna bridge serve              # in the foreground
luna bridge serve --detach     # in the background; the log is in the host's directory
luna bridge serve --dev        # reload the luna-side modules when they change, log every call
```

Raramente lo si avvia a mano. Per impostazione predefinita l'SDK avvia l'host da solo alla prima chiamata (`luna.config{server = "auto"}`), e un secondo `serve` dello stesso progetto trova il primo ed esce con 0. L'host è un processo per applicazione, qualunque sia il numero di stati Lua del motore: ognuno è un client con il proprio sandbox lato luna. Un host staccato se ne va 10 secondi dopo l'ultimo client.

L'host parla con il motore tramite pipe con nome, in una directory che solo il tuo utente può leggere (`$XDG_RUNTIME_DIR`, altrimenti la cache di luna). Un token sbagliato viene scartato senza risposta.

## L'SDK

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")

luna.config{ server = "auto", luna = "/usr/local/bin/luna", timeout = 10 }
```

`luna.config` è facoltativo e va prima della prima chiamata. `server = "attach"` si aspetta un host già in esecuzione, `luna` è il percorso di luna quando non è nel `PATH`, e `timeout` è in secondi.

`luna.config{ sleep = fn }` dà all'SDK lo sleep proprio del motore, una funzione di secondi che attende senza usare la CPU (`love.timer.sleep` in LÖVE; l'`engine.lua` di un pacchetto può impostarla). L'SDK attende mentre avvia l'host e mentre aspetta una risposta, e usa lo sleep del motore su ogni sistema. Senza, POSIX usa lo `sleep` del sistema; Windows non ha nulla con cui un Lua puro possa attendere (gli sleep di `cmd` sono a secondi interi, e avviare un processo a ogni tick farebbe lampeggiare una console in un programma con finestra), così l'SDK legge l'orologio finché il tempo non è passato: tiene occupato un core mentre attende. Un motore su Windows dovrebbe fornire uno `sleep`.

**Chiamare un modulo di @std.** `luna.std.<modulo>.<funzione>(…)` è un proxy pigro: la prima chiamata si connette.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
print(luna.std.json.encode({ 1, 2, 3 }))
print(luna.std.text.trim("  hi  "))
```

**Usare `require`.** Dopo `luna.setup()`, il `require` del motore conosce `@std`:

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
luna.setup()
local json = require("@std.json")
local data = json.decode('{"x": 1}')
```

**Handle.** Un valore che non si può copiare (una connessione, un oggetto con metodi) resta in luna. Il motore riceve un handle i cui metodi sono chiamate:

```lua no-run
# ---@diagnostic disable: undefined-global
local db = luna.std.sqlite.open("save.db")
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
local rows = db:query("SELECT * FROM scores")   -- a list of tables, by value
db:close()                                       -- or luna.release(db)
```

I campi non sono proxati: `db.path` non è un campo della connessione, attraversano solo le chiamate. Dove il Lua del motore ha `__gc` sulle tabelle, un handle non più usato si rilascia da solo.

**Errori.** Attraversano come in [`@std`]. Una funzione che restituisce `nil, messaggio, codice` restituisce lo stesso nel motore. Un errore sollevato in luna viene sollevato nel motore, con il messaggio di luna preceduto da `[luna]`.

```lua no-run
# ---@diagnostic disable: undefined-global
local text, message, code = luna.std.fs.read("missing.txt")
-- nil   "…"   "not_found"
local ok, err = pcall(luna.std.json.decode, "{")   -- err starts with "[luna] "
```

**Il tuo codice lato luna.** I file della directory `bridge/` sono moduli che l'host carica. `bridge/scores.lua` con una funzione `top` si chiama con `luna.call`:

```lua no-run
# ---@diagnostic disable: undefined-global
local best = luna.call("scores.top", 10)
```

`luna.run(codice, …)` esegue un frammento di Lua nel box del client, con `@std` disponibile, e restituisce ciò che restituisce.

**Senza bloccare il frame.** `luna.async(destinazione, …)` avvia una chiamata e restituisce subito un job. `luna.update()` legge le risposte pronte e serve le funzioni del motore che luna ha chiamato: mettilo nel ciclo dei frame.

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

**Lasciare che luna chiami il motore.** `luna.expose(nome, fn)` offre una funzione del motore. Il codice lato luna, in `bridge/` o in `luna.run`, la chiama con `@std.bridge`:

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

La chiamata attende la risposta del motore, e il motore risponde mentre aspetta in una chiamata o in `luna.update()`. Fuori da un host bridge, `bridge.engine.x()` solleva "not in a bridge".

**Uscire.** `luna.close()` saluta l'host. Fallo quando il gioco finisce.

## Pacchetti di bridge

Un motore ha un'API che il codice lato luna può voler chiamare (la finestra di LÖVE, la posizione di un giocatore di Cuberite). Non sta in luna: è un **pacchetto di bridge**, una libreria luna con due lati.

- Il **lato luna** è un modulo normale (`require("love_bridge")` in `bridge/*.lua`) con annotazioni di ciò che il motore offre, così l'editor lo completa.
- Il **lato motore** è un file di Lua di base, `<modulo>/engine.lua`, che chiama `luna.expose` con l'API del motore. Il motore lo carica con `luna.use`.

Installa un pacchetto con `luna bridge add` e carica il suo lato motore negli script del motore con `luna.use("<pacchetto>/<modulo>")`:

```sh
luna bridge add github.com/lunaboxhq/love_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local love_bridge = luna.use("github.com/lunaboxhq/love_bridge/love_bridge")
love_bridge.install(love)   -- what that package defines; here, offers love's functions to luna
```

`luna.use` legge `.luna/deps/…/<modulo>/engine.lua` nel progetto, dove `luna bridge add` ha messo il pacchetto. Esegue il file una volta, con l'SDK come `...`, e restituisce ciò che il file restituisce. Rifiuta i nomi con `..`. Se il pacchetto non c'è, dice di eseguire `luna bridge add`.

Per scrivere un pacchetto, fai una libreria luna (`luna init`, `[package]` in `Luna.toml`) con `src/<modulo>.lua` per il lato luna e `src/<modulo>/engine.lua` per il lato motore:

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

I primi due pacchetti sono `github.com/lunaboxhq/love_bridge` e `github.com/lunaboxhq/cuberite_bridge`, ciascuno provato con il motore reale nel proprio repository.

### Esempio: LÖVE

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

In `bridge/*.lua`, `local love = require("love_bridge")` dà all'editor i nomi delle funzioni che il pacchetto offre.

### Esempio: Cuberite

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

Lato luna, `bridge/chat.lua` può salvare il messaggio in SQLite, chiamare un'API HTTP e rispondere con il `require("cuberite_bridge")` del pacchetto.

## I valori che attraversano

- **Copiati:** nil, booleani, numeri, stringhe e tabelle di questi. Una tabella è un albero: niente cicli né metatabelle. L'SDK non ha un tipo int64: un int64 di luna arriva come una tabella `luna.int64` con le cifre in `value` (`tostring` le dà), e rimandarlo dà a luna un int64. Una tabella di dati con una chiave `__luna` propria è un dato, mai un handle.
- **Handle:** userdata, tabelle con una metatabella attiva (`__index`, `__call`…) e funzioni di luna restano in luna e arrivano al motore come handle.
- **Le funzioni che vanno in luna** diventano callback che luna chiama mentre il motore attende. Vivono fino a `luna.close()`.
- Una costante di un modulo (`luna.std.math.pi`) non si può leggere, perché attraversano solo le chiamate.

## Distribuirlo

```sh
luna bridge bundle -t linux/amd64
```

`bundle` costruisce l'host come binario autonomo in `luna/bin/luna-<os>-<arch>`, con solo i moduli `@std` che gli script usano (trovati da `luna.std.<nome>` e da `require("@std.<nome>")` letterale, più `[bridge] std`) e i tuoi moduli lato luna. L'avvio automatico dell'SDK preferisce quel binario, così i giocatori non devono avere luna installato.

Le chiamate che la scansione non vede (`luna.std[nome]` con un nome calcolato) falliscono in un bundle con `@std.<nome> is not in this host`: elenca il modulo in `Luna.toml` e rifai il bundle.

```toml
[bridge]
std = ["semver", "text"]
```

`luna bridge add <pacchetto>…` è `luna add` sul progetto del bridge: pacchetti di bridge e ogni altra libreria luna.

## Limiti

- Solo Linux per ora. Le pipe sono FIFO Unix; Windows e macOS arriveranno con i loro target.
- Il motore ha bisogno di `os` e `io`. I motori che li tolgono (mod in sandbox) non sono supportati, e `require("luna")` lo dice.
- I campi di un handle non sono proxati. Solo i metodi.
- Un client che muore senza `luna.close()` viene notato entro un secondo (l'host controlla il suo processo) e i suoi handle sono rilasciati. Se l'host muore, la chiamata successiva solleva `[luna] the host is gone`; con `server = "auto"` la chiamata dopo avvia di nuovo un host. Un handle di una connessione chiusa solleva `handle of a closed connection`.
- L'SDK trova il progetto da dove sta `luna/init.lua` (spostare il progetto va bene), poi dalla directory scritta da `init`. Un progetto raggiunto tramite un link simbolico richiede `luna.config{ root = <percorso reale> }`.
- `--dev` non osserva dentro un binario impacchettato: i suoi moduli sono incorporati.
- Ogni chiamata attraversa una pipe. Fai chiamate grosse (una chiamata che fa il lavoro, non una per elemento) e usa `luna.async` in un ciclo di frame.
- I messaggi sono al massimo di 16 MiB.

Il progetto e le sue decisioni sono in `internals/specs/luna-bridge.md`.
