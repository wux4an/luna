---
title: Un comando todo
order: 10
---

# Un comando todo

Alla fine avrai un comando `todo`. Aggiunge, elenca e completa le voci, e le conserva in `todos.json` nella directory dove lo esegui. Avrai anche un test per il codice di memorizzazione e un binario in `dist/`.

Il comando usa [`@std.cli`] per i suoi sottocomandi, [`@std.fs`] per leggere e scrivere il file, e [`@std.json`] per il formato del file.

## Crea il progetto

Crea un progetto e rimuovi il modulo di esempio e il suo test. Scrivi i tuoi.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Conserva i todo

Il codice di memorizzazione va in `src/store.lua`. Ha due funzioni, `load` e `save`. Un file mancante equivale a un elenco vuoto. Ogni altro fallimento torna come `nil` e un messaggio, come descrive [la convenzione degli errori](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- I todo in `path`: un array di tabelle con `text` e `done`. Un file mancante è un array vuoto.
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

--- Scrive i todo in `path`, sostituendo il file.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` contrassegna una tabella vuota come array JSON, quindi il file contiene `[]` e non `{}`. L'opzione `atomic` di `fs.write` scrive un file temporaneo e lo rinomina sopra quello vecchio. Un crash non lascia mai metà file.

## Scrivi i comandi

Il comando va in `src/main.lua`. [`@std.cli`] costruisce i comandi a partire da una riga d'uso, una descrizione e una funzione. `<text>` è un argomento obbligatorio. `<number:int>` è un argomento che deve essere un numero intero.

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

`os.exit(app:run())` esegue il comando che indicano gli argomenti, e termina con il suo codice. L'aiuto, gli errori di uso e i codici di uscita vengono da `@std.cli`, quindi non ne scrivi nessuno.

## Prova i comandi

In un progetto, `luna run --` passa gli argomenti al punto di ingresso, `src/main.lua`:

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

Completa la prima voce, poi prova un numero che non esiste:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

Il secondo comando termina con il codice 1. Il file `todos.json` appare nella directory dove esegui il comando.

## Verifica la memorizzazione

Il test in `tests/store_test.lua` usa una directory temporanea per ogni test, quindi non tocca mai il tuo `todos.json`. I suoi hook creano la directory, e la rimuovono alla fine.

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

Esegui `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Compila il binario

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

La riga `resolve` elenca i moduli che il binario include. Dentro ci sono solo i moduli di `@std` di cui il programma ha bisogno. Esegui il binario da qualsiasi directory che debba contenere `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Concetti](../concepts/binary.md) spiega che cosa entra in un binario.

Vedi anche: [Il tuo primo progetto](../start/project.md) per i file del progetto, e [Un accorciatore di link](shortener.md) per un server web.
