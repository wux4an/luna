---
title: O comandă de sarcini
order: 10
---

# O comandă de sarcini

Până la final vei avea o comandă `todo`. Adaugă, listează și finalizează elemente și le ține în `todos.json`, în directorul în care rulezi comanda. Vei avea și un test pentru codul de stocare, plus un binar în `dist/`.

Comanda folosește [`@std.cli`] pentru subcomenzi, [`@std.fs`] ca să citească și să scrie fișierul și [`@std.json`] pentru formatul fișierului.

## Creează proiectul

Creează un proiect și șterge modulul de exemplu și testul lui. Scrii tu propriile fișiere.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Stochează sarcinile

Codul de stocare merge în `src/store.lua`. Are două funcții, `load` și `save`. Un fișier lipsă înseamnă o listă goală. Orice alt eșec se întoarce ca `nil` și un mesaj, după cum descrie [convenția erorilor](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- Todo-urile din `path`: o listă de tabele cu `text` și `done`. Un fișier lipsă este o listă goală.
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

--- Scrie todo-urile în `path`, înlocuind fișierul.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marchează un tabel gol ca listă JSON, deci fișierul conține `[]` și nu `{}`. Opțiunea `atomic` a lui `fs.write` scrie un fișier temporar și îl redenumește peste cel vechi. O oprire nu lasă niciodată jumătate de fișier.

## Scrie comenzile

Comanda merge în `src/main.lua`. [`@std.cli`] creează comenzile dintr-o linie de utilizare, o descriere și o funcție. `<text>` este un argument obligatoriu. `<number:int>` este un argument care trebuie să fie un număr întreg.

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

`os.exit(app:run())` rulează comanda pe care o numesc argumentele și iese cu codul ei. Ajutorul, erorile de utilizare și codurile de ieșire vin de la `@std.cli`, deci tu nu le scrii.

## Încearcă comenzile

Într-un proiect, `luna run --` trimite argumentele către punctul de intrare, `src/main.lua`:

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

Finalizează primul element, apoi încearcă un număr care nu există:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

A doua comandă iese cu codul 1. Fișierul `todos.json` apare în directorul în care rulezi comanda.

## Testează stocarea

Testul din `tests/store_test.lua` folosește un director temporar pentru fiecare test, deci nu atinge niciodată `todos.json`. Cârligele lui creează directorul și îl șterg după aceea.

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

Rulează `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Compilează binarul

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

Linia `resolve` listează modulele pe care le include binarul. În el intră doar modulele `@std` pe care le cere programul. Rulează binarul din orice director care ar trebui să conțină `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Concepte](../concepts/binary.md) explică ce intră într-un binar.

Vezi și: [Primul tău proiect](../start/project.md) pentru fișierele proiectului și [Un scurtător de linkuri](shortener.md) pentru un server web.
