---
title: Usar o luna dentro do LÖVE, Cuberite e outros motores
order: 6
---

# Usar o luna dentro do LÖVE, Cuberite e outros motores

Alguns programas trazem o seu próprio Lua: LÖVE, Cuberite, mods de jogos. Os scripts deles não podem executar o luna, então lhes falta o [`@std`]: nem JSON, nem SQLite, nem HTTP. A **simbiose** resolve isso. O luna roda ao lado do motor como um processo separado, o *host*, e os scripts do motor chegam a ele por um pequeno arquivo Lua, o SDK. `luna bridge` faz os dois.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local json = luna.std.json
print(json.encode({ ok = true }))   --> {"ok":true}
```

O motor mantém o seu Lua. Só as chamadas atravessam: `luna.std.json.encode(x)` roda no luna e o resultado volta.

## Preparar o projeto de um motor

No diretório do projeto do motor:

```sh
luna bridge init             # or: luna bridge init path/to/project
```

Escreve `luna/init.lua` (o SDK), uma tabela `[bridge]` no `Luna.toml` (o arquivo é criado se faltar) e o diretório `bridge/` para seus módulos do lado do luna. Nada é sobrescrito. O luna não conhece nenhum motor: o comando é o mesmo para qualquer programa que embute Lua. O que um motor específico precisa vem como **pacote de bridge** (veja abaixo). As chaves de `[bridge]` são `std` (módulos extras do `@std` para o `bundle`) e `modules` (o diretório dos módulos do lado do luna, `bridge/` por padrão).

O SDK é um arquivo de Lua básico. Usa só `io`, `os`, `string`, `table` e `math`, e roda em Lua 5.1 a 5.4 e LuaJIT.

## Executar o host

```sh
luna bridge serve              # in the foreground
luna bridge serve --detach     # in the background; the log is in the host's directory
luna bridge serve --dev        # reload the luna-side modules when they change, log every call
```

Raramente você o inicia à mão. Por padrão o SDK inicia o host sozinho na primeira chamada (`luna.config{server = "auto"}`), e um segundo `serve` do mesmo projeto encontra o primeiro e sai com 0. O host é um processo por aplicativo, seja qual for o número de estados Lua do motor: cada um é um cliente com o seu próprio sandbox do lado do luna. Um host destacado sai 10 segundos depois do último cliente.

O host fala com o motor por pipes nomeados, num diretório que só o seu usuário pode ler (`$XDG_RUNTIME_DIR`, ou o cache do luna). Um token errado é descartado sem resposta.

## O SDK

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")

luna.config{ server = "auto", luna = "/usr/local/bin/luna", timeout = 10 }
```

`luna.config` é opcional e vai antes da primeira chamada. `server = "attach"` espera um host que já está rodando, `luna` é o caminho do luna quando ele não está no `PATH`, e `timeout` é em segundos.

`luna.config{ sleep = fn }` dá ao SDK o sleep próprio do motor, uma função de segundos que espera sem usar a CPU (`love.timer.sleep` no LÖVE; o `engine.lua` de um pacote pode defini-la). O SDK espera enquanto inicia o host e enquanto espera uma resposta, e usa o sleep do motor em todos os sistemas. Sem ele, o POSIX usa o `sleep` do sistema; o Windows não tem nada com que um Lua puro possa esperar (os sleeps do `cmd` são de segundos inteiros, e iniciar um processo a cada tique faria piscar um console num programa com janela), então o SDK lê o relógio até o tempo passar: mantém um núcleo ocupado enquanto espera. Um motor no Windows deveria fornecer um `sleep`.

**Chamar um módulo do @std.** `luna.std.<módulo>.<função>(…)` é um proxy preguiçoso: a primeira chamada conecta.

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
print(luna.std.json.encode({ 1, 2, 3 }))
print(luna.std.text.trim("  hi  "))
```

**Usar `require`.** Depois de `luna.setup()`, o `require` do motor conhece o `@std`:

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
luna.setup()
local json = require("@std.json")
local data = json.decode('{"x": 1}')
```

**Handles.** Um valor que não pode ser copiado (uma conexão, um objeto com métodos) fica no luna. O motor recebe um handle cujos métodos são chamadas:

```lua no-run
# ---@diagnostic disable: undefined-global
local db = luna.std.sqlite.open("save.db")
db:exec("CREATE TABLE IF NOT EXISTS scores (name TEXT, points INTEGER)")
local rows = db:all("SELECT * FROM scores")     -- a list of tables, by value
db:close()                                       -- or luna.release(db)
```

Os campos não são proxificados: `db.path` não é um campo da conexão, só as chamadas atravessam. Onde o Lua do motor tem `__gc` em tabelas, um handle que não é mais usado se libera sozinho.

**Erros.** Atravessam como no [`@std`]. Uma função que devolve `nil, mensagem, código` devolve o mesmo no motor. Um erro lançado no luna é lançado no motor, com a mensagem do luna e `[luna]` na frente.

```lua no-run
# ---@diagnostic disable: undefined-global
local text, message, code = luna.std.fs.read("missing.txt")
-- nil   "…"   "not_found"
local ok, err = pcall(luna.std.json.decode, "{")   -- err starts with "[luna] "
```

**Seu código do lado do luna.** Os arquivos do diretório `bridge/` são módulos que o host carrega. `bridge/scores.lua` com uma função `top` é chamado com `luna.call`:

```lua no-run
# ---@diagnostic disable: undefined-global
local best = luna.call("scores.top", 10)
```

`luna.run(código, …)` executa um trecho de Lua no box do cliente, com o `@std` disponível, e devolve o que ele devolver.

**Sem bloquear o frame.** `luna.async(alvo, …)` inicia uma chamada e devolve um job na hora. `luna.update()` lê as respostas que estão prontas e atende as funções do motor que o luna chamou: coloque-o no laço de frames.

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

**Deixar o luna chamar o motor.** `luna.expose(nome, fn)` oferece uma função do motor. O código do lado do luna, em `bridge/` ou em `luna.run`, a chama com `@std.bridge`:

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

A chamada espera a resposta do motor, e o motor responde enquanto espera numa chamada ou em `luna.update()`. Fora de um host de bridge, `bridge.engine.x()` lança "not in a bridge".

**Sair.** `luna.close()` se despede do host. Faça isso quando o jogo terminar.

## Pacotes de bridge

Um motor tem uma API que o código do lado do luna pode querer chamar (a janela do LÖVE, a posição de um jogador do Cuberite). Isso não está no luna: é um **pacote de bridge**, uma biblioteca do luna com dois lados.

- O **lado do luna** é um módulo comum (`require("love_bridge")` em `bridge/*.lua`) com anotações do que o motor oferece, para o editor completar.
- O **lado do motor** é um arquivo de Lua básico, `<módulo>/engine.lua`, que chama `luna.expose` com a API do motor. O motor o carrega com `luna.use`.

Instale um pacote com `luna bridge add` e carregue seu lado do motor nos scripts do motor com `luna.use("<pacote>/<módulo>")`:

```sh
luna bridge add github.com/lunaboxhq/love_bridge
```

```lua no-run
# ---@diagnostic disable: undefined-global
local luna = require("luna")
local love_bridge = luna.use("github.com/lunaboxhq/love_bridge/love_bridge")
love_bridge.install(love)   -- what that package defines; here, offers love's functions to luna
```

`luna.use` lê `.luna/deps/…/<módulo>/engine.lua` no projeto, onde o `luna bridge add` pôs o pacote. Executa o arquivo uma vez, com o SDK como seu `...`, e devolve o que o arquivo devolve. Recusa nomes com `..`. Se o pacote não estiver lá, diz para executar `luna bridge add`.

Para escrever um pacote, faça uma biblioteca do luna (`luna init`, `[package]` no `Luna.toml`) com `src/<módulo>.lua` para o lado do luna e `src/<módulo>/engine.lua` para o lado do motor:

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

Os dois primeiros pacotes são `github.com/lunaboxhq/love_bridge` e `github.com/lunaboxhq/cuberite_bridge`, cada um testado com o motor real em seu próprio repositório.

### Exemplo: LÖVE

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

Em `bridge/*.lua`, `local love = require("love_bridge")` dá ao editor os nomes das funções que o pacote oferece.

### Exemplo: Cuberite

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

Do lado do luna, `bridge/chat.lua` pode gravar a mensagem no SQLite, chamar uma API HTTP e responder pelo `require("cuberite_bridge")` do pacote.

## Valores que atravessam

- **Copiados:** nil, booleanos, números, strings e tabelas deles. Uma tabela é uma árvore: sem ciclos nem metatabelas. O SDK não tem tipo int64: um int64 do luna chega como uma tabela `luna.int64` com os dígitos em `value` (`tostring` os dá), e enviá-lo de volta dá ao luna um int64. Uma tabela de dados com uma chave `__luna` própria é dado, nunca um handle.
- **Handles:** userdata, tabelas com uma metatabela que age (`__index`, `__call`…) e funções do luna ficam no luna e chegam ao motor como um handle.
- **Funções que vão para o luna** viram callbacks que o luna chama enquanto o motor espera. Vivem até `luna.close()`.
- Uma constante de um módulo (`luna.std.math.pi`) não pode ser lida, porque só as chamadas atravessam.

## Distribuir

```sh
luna bridge bundle -t linux/amd64
```

O `bundle` constrói o host como um binário independente em `luna/bin/luna-<so>-<arq>`, só com os módulos do `@std` que os scripts usam (achados por `luna.std.<nome>` e por `require("@std.<nome>")` literal, mais `[bridge] std`) e seus módulos do lado do luna. A partida automática do SDK prefere esse binário, então os jogadores não precisam ter o luna instalado.

Chamadas que a análise não vê (`luna.std[nome]` com um nome calculado) falham num bundle com `@std.<nome> is not in this host`: liste o módulo em `Luna.toml` e faça o bundle de novo.

```toml
[bridge]
std = ["semver", "text"]
```

`luna bridge add <pacote>…` é o `luna add` no projeto do bridge: pacotes de bridge e qualquer outra biblioteca do luna.

## Limites

- Só Linux por enquanto. Os pipes são FIFOs do Unix; Windows e macOS virão com seus targets.
- O motor precisa de `os` e `io`. Motores que os removem (mods em sandbox) não são suportados, e `require("luna")` avisa.
- Os campos de um handle não são proxificados. Só os métodos.
- Um cliente que morre sem `luna.close()` é notado em um segundo (o host verifica o processo) e seus handles são liberados. Se o host morre, a próxima chamada lança `[luna] the host is gone`; com `server = "auto"` a chamada seguinte inicia um host de novo. Um handle de uma conexão fechada lança `handle of a closed connection`.
- O SDK acha o projeto por onde está `luna/init.lua` (mover o projeto não importa), depois pelo diretório que o `init` escreveu. Um projeto alcançado por um link simbólico precisa de `luna.config{ root = <caminho real> }`.
- `--dev` não observa dentro de um binário empacotado: seus módulos estão embutidos.
- Cada chamada atravessa um pipe. Faça chamadas grossas (uma chamada que faz o trabalho, não uma por item) e use `luna.async` num laço de frames.
- As mensagens têm no máximo 16 MiB.

O desenho e suas decisões estão em `internals/specs/luna-bridge.md`.
