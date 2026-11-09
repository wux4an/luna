---
title: Leia, escreva e observe arquivos
order: 120
---

# Leia, escreva e observe arquivos

[`@std.fs`] lê e escreve arquivos, lista diretórios e observa mudanças. [`@std.path`] monta e divide os caminhos que ele usa. Toda função que pode falhar retorna `nil`, uma mensagem e um código, então verifique o resultado antes de usá-lo.

## Leia um arquivo

[`fs.read`] retorna o arquivo inteiro como uma string. Verifique o primeiro resultado, que é `nil` em caso de falha:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Um arquivo ausente gera `nil`, uma mensagem e o código `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Escreva e acrescente

[`fs.write`] cria o arquivo ou substitui o seu conteúdo. [`fs.append`] acrescenta ao final. Com `parents = true`, `fs.write` cria os diretórios que faltam acima do arquivo:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Com `atomic = true`, `fs.write` escreve um arquivo temporário e o renomeia sobre o destino. Um leitor então vê o texto antigo ou o texto novo, nunca uma parte de cada um.

## Leia um arquivo linha por linha

[`fs.lines`] retorna um iterador sobre as linhas, sem as quebras de linha. Uma última linha sem quebra de linha também é incluída:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Liste um diretório

[`fs.list`] retorna os nomes de um diretório, em ordem. [`fs.walk`] retorna cada entrada abaixo de um diretório, em profundidade, e [`fs.glob`] retorna os caminhos que casam com um padrão:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Verifique um caminho

[`fs.exists`] informa se um caminho existe. [`fs.is_file`] e [`fs.is_dir`] informam o que ele é. [`fs.stat`] retorna o tamanho em bytes, a data de modificação e o tipo de um caminho:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Monte caminhos

[`path.join`] junta as suas partes com `/` e limpa o resultado. [`path.basename`], [`path.dirname`] e [`path.ext`] dividem um caminho:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Use um diretório temporário

[`fs.temp_dir`] cria um diretório que só este usuário pode ler. Remova-o com [`fs.remove`] e `recursive = true` quando o trabalho terminar:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Observe mudanças

[`fs.watch`] informa os arquivos e diretórios que mudam. O seu iterador `events` espera o próximo lote de mudanças, então o laço abaixo roda até o programa parar:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Cada evento tem um `kind` que é `create`, `modify` ou `remove`, e o `path` que mudou. Um salvamento atômico é um `modify`.

## O que pode dar errado

- `not_found`: o caminho não existe. Verifique o caminho antes de lê-lo.
- `permission`: o programa não pode ler nem escrever no caminho. Verifique as permissões com [`fs.stat`].
- `exists`: [`fs.mkdir`] encontrou um caminho que já existe. Use `parents = true` para pular os diretórios existentes.

## Veja também

- [Leia arquivos de configuração](settings.md): os formatos de arquivos de configuração.
- [Reinicie a cada salvamento](watch.md): como `luna run --watch` usa o mesmo observador.
