---
title: Um comando de tarefas
order: 10
---

# Um comando de tarefas

Ao final, você terá um comando `todo`. Ele adiciona, lista e conclui itens, e guarda-os em `todos.json` no diretório onde você executa o comando. Você também terá um teste para o código de armazenamento e um binário em `dist/`.

O comando usa [`@std.cli`] para os seus subcomandos, [`@std.fs`] para ler e gravar o arquivo, e [`@std.json`] para o formato do arquivo.

## Criar o projeto

Crie um projeto e remova o módulo de exemplo e o seu teste. Você escreve os seus próprios.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Armazenar as tarefas

O código de armazenamento vai em `src/store.lua`. Ele tem duas funções, `load` e `save`. Um arquivo ausente conta como uma lista vazia. Qualquer outra falha volta como `nil` e uma mensagem, como descreve [a convenção de erro](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- Os todos em `path`: uma lista de tabelas com `text` e `done`. Um arquivo ausente é uma lista vazia.
---@param path string
---@return table? items
---@return string? err
function store.load(path)
  local text, err, code = fs.read(path)
  if not text then
    if code == "not_found" then return json.array() end
    return nil, err
  end
  local items, decode_err = json.decode(text)
  if not items then return nil, decode_err end
  return items
end

--- Grava os todos em `path`, substituindo o arquivo.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marca uma tabela vazia como uma lista JSON, então o arquivo guarda `[]` e não `{}`. A opção `atomic` de `fs.write` grava um arquivo temporário e o renomeia sobre o antigo. Uma falha nunca deixa um arquivo pela metade.

## Escrever os comandos

O comando vai em `src/main.lua`. O [`@std.cli`] constrói os comandos a partir de uma linha de uso, uma descrição e uma função. `<text>` é um argumento obrigatório. `<number:int>` é um argumento que precisa ser um número inteiro.

```lua no-run
-- src/main.lua
local cli = require("@std.cli")
local store = require("store")

local FILE = "todos.json"

local app = cli.app("todo", "Keep a list of things to do.")

app:command("add <text>", "Add a todo", function(ctx)
  local items = assert(store.load(FILE))
  items[#items + 1] = {text = ctx.args.text, done = false}
  assert(store.save(FILE, items))
  ctx:print("added %d: %s", #items, ctx.args.text)
end):arg("text", "what to do")

app:command("list", "List the todos", function(ctx)
  for i, item in ipairs(assert(store.load(FILE))) do
    ctx:print("%d. [%s] %s", i, item.done and "x" or " ", item.text)
  end
end)

app:command("done <number:int>", "Mark a todo as done", function(ctx)
  local items = assert(store.load(FILE))
  local item = items[ctx.args.number]
  if not item then
    return ctx:error("there is no todo number %d", ctx.args.number)
  end
  item.done = true
  assert(store.save(FILE, items))
  ctx:print("done: %s", item.text)
end):arg("number", "the number from list")

os.exit(app:run())
```

`os.exit(app:run())` executa o comando que os argumentos indicam, e sai com o código dele. A ajuda, os erros de uso e os códigos de saída vêm do `@std.cli`, então você não escreve nenhum deles.

## Testar os comandos

Em um projeto, `luna run --` passa os argumentos para o ponto de entrada, `src/main.lua`:

```sh
luna run -- add "buy milk"
luna run -- add "write the guide"
luna run -- list
```

```text
added 1: buy milk
added 2: write the guide
1. [ ] buy milk
2. [ ] write the guide
```

Conclua o primeiro item, depois tente um número que não existe:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

O segundo comando sai com o código 1. O arquivo `todos.json` aparece no diretório onde você executa o comando.

## Testar o armazenamento

O teste em `tests/store_test.lua` usa um diretório temporário para cada teste, então nunca toca no seu `todos.json`. Os seus ganchos criam o diretório e o removem depois.

```lua no-run
-- tests/store_test.lua
local test = require("@std.test")
local fs = require("@std.fs")
local store = require("store")

test.describe("store", function()
  local dir

  test.before_each(function()
    dir = assert(fs.temp_dir())
  end)

  test.after_each(function()
    assert(fs.remove(dir, {recursive = true}))
  end)

  test("a missing file is an empty list", function()
    local items = assert(store.load(dir .. "/todos.json"))
    test.eq(#items, 0)
  end)

  test("saves and loads the todos", function()
    local path = dir .. "/todos.json"
    assert(store.save(path, {{text = "buy milk", done = false}}))
    local items = assert(store.load(path))
    test.eq(items[1].text, "buy milk")
    test.eq(items[1].done, false)
  end)
end)
```

Execute `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Gerar o binário

```sh
luna build
```

```text
☾ luna build  todo 0.1.0 · speed · linux/amd64
  ✓ resolve     lua: src/main.lua + 1 module · @std: cli, cli.internal.locales, color, env, fmt, fs, i18n, i18n.internal.plural, int64, json, path, signal, text, time, toml, tty, utf8
  ✓ compile     3 objects
  ✓ link        925 KB
● built todo 0.1.0 in 3.2 s
  dist/todo   925 KB
```

A linha `resolve` lista os módulos que o binário inclui. Só os módulos de `@std` que o programa requer entram nele. Execute o binário a partir de qualquer diretório que deva conter o `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Conceitos](../concepts/binary.md) explica o que entra em um binário.

Veja também: [Seu primeiro projeto](../start/project.md), com os arquivos do projeto, e [Um encurtador de links](shortener.md), com um servidor web.
