---
title: Una ordre per a tasques pendents
order: 10
---

# Una ordre per a tasques pendents

Al final tindràs una ordre `todo`. Afegeix, llista i completa tasques, i les guarda a `todos.json` al directori on l'executes. També tindràs una prova per al codi d'emmagatzematge i un binari a `dist/`.

L'ordre fa servir [`@std.cli`] per als seus subordres, [`@std.fs`] per llegir i escriure el fitxer, i [`@std.json`] per al format del fitxer.

## Crea el projecte

Crea un projecte i elimina el mòdul d'exemple i la seva prova. Tu escriuràs els teus propis.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Guarda les tasques

El codi d'emmagatzematge va a `src/store.lua`. Té dues funcions, `load` i `save`. Un fitxer que falta compta com una llista buida. Qualsevol altra fallada torna com `nil` i un missatge, tal com descriu [la convenció d'errors](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- Les tasques de `path`: una llista de taules amb `text` i `done`. Un fitxer que falta és una llista buida.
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

--- Escriu les tasques a `path`, substituint el fitxer.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marca una taula buida com a matriu JSON, de manera que el fitxer conté `[]` i no `{}`. L'opció `atomic` de `fs.write` escriu un fitxer temporal i el reanomena sobre l'antic. Un error en mig de l'escriptura mai no deixa un fitxer a mitges.

## Escriu les ordres

L'ordre va a `src/main.lua`. [`@std.cli`] crea les ordres a partir d'una línia d'ús, una descripció i una funció. `<text>` és un argument obligatori. `<number:int>` és un argument que ha de ser un nombre enter.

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

`os.exit(app:run())` executa l'ordre que nomenen els arguments, i surt amb el seu codi. L'ajuda, els errors d'ús i els codis de sortida vénen de `@std.cli`, de manera que tu no n'escrius cap.

## Prova les ordres

En un projecte, `luna run --` passa els arguments al punt d'entrada, `src/main.lua`:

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

Completa la primera tasca, i després prova un número que no existeix:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

La segona ordre surt amb el codi 1. El fitxer `todos.json` apareix al directori on executes l'ordre.

## Prova l'emmagatzematge

La prova de `tests/store_test.lua` fa servir un directori temporal per a cada prova, de manera que mai no toca el teu `todos.json`. Els seus hooks creen el directori, i després l'eliminen.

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

Executa `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Compila el binari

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

La línia `resolve` llista els mòduls que inclou el binari. Només hi són els mòduls de `@std` que requereix el programa. Executa el binari des de qualsevol directori que hagi de contenir `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Conceptes](../concepts/binary.md) explica què entra en un binari.

Vegeu també: [El teu primer projecte](../start/project.md) per als fitxers del projecte, i [Un acortador d'enllaços](shortener.md) per a un servidor web.
