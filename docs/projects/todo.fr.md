---
title: Une commande todo
order: 10
---

# Une commande todo

À la fin, vous avez une commande `todo`. Elle ajoute, liste et termine des tâches, et elle les garde dans `todos.json` dans le dossier où vous la lancez. Vous avez aussi un test pour le code de stockage et un binaire dans `dist/`.

La commande utilise [`@std.cli`] pour ses sous-commandes, [`@std.fs`] pour lire et écrire le fichier, et [`@std.json`] pour le format du fichier.

## Créer le projet

Créez un projet et supprimez le module d'exemple ainsi que son test. Vous écrivez les vôtres.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Stocker les todos

Le code de stockage va dans `src/store.lua`. Il a deux fonctions, `load` et `save`. Un fichier absent compte comme une liste vide. Tout autre échec revient comme `nil` et un message, comme le décrit [la convention d'erreur](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- Les todos de `path` : une liste de tables avec `text` et `done`. Un fichier absent donne une liste vide.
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

--- Écrit les todos dans `path`, en remplaçant le fichier.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marque une table vide comme un liste JSON, donc le fichier contient `[]` et non `{}`. L'option `atomic` de `fs.write` écrit un fichier temporaire, puis le renomme par-dessus l'ancien. Un plantage ne laisse jamais un fichier à moitié écrit.

## Écrire les commandes

La commande va dans `src/main.lua`. [`@std.cli`] crée les commandes à partir d'une ligne d'usage, d'une description et d'une fonction. `<text>` est un argument obligatoire. `<number:int>` est un argument qui doit être un entier.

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

`os.exit(app:run())` exécute la commande que nomment les arguments, et quitte avec son code. L'aide, les erreurs d'usage et les codes de sortie viennent de `@std.cli`, donc vous n'en écrivez aucun.

## Essayer les commandes

Dans un projet, `luna run --` passe les arguments au point d'entrée, `src/main.lua` :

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

Terminez le premier élément, puis essayez un numéro qui n'existe pas :

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

La deuxième commande quitte avec le code 1. Le fichier `todos.json` apparaît dans le dossier où vous lancez la commande.

## Tester le stockage

Le test dans `tests/store_test.lua` utilise un dossier temporaire pour chaque test, donc il ne touche jamais à votre `todos.json`. Ses hooks créent le dossier, puis le suppriment après.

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

Lancez `luna test` :

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Compiler le binaire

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

La ligne `resolve` liste les modules que le binaire inclut. Seuls les modules `@std` que le programme requiert y figurent. Lancez le binaire depuis n'importe quel dossier qui doit contenir `todos.json` :

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Concepts](../concepts/binary.md) explique ce qui entre dans un binaire.

Voir aussi : [Votre premier projet](../start/project.md) pour les fichiers du projet, et [Un raccourcisseur de liens](shortener.md) pour un serveur web.
