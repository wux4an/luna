---
title: Un comando de tareas pendientes
order: 10
---

# Un comando de tareas pendientes

Al final tendrás un comando `todo`. Añade, lista y completa elementos, y los guarda en `todos.json` en el directorio desde el que lo ejecutas. También tendrás una prueba para el código de almacenamiento y un binario en `dist/`.

El comando usa [`@std.cli`] para sus subcomandos, [`@std.fs`] para leer y escribir el archivo, y [`@std.json`] para el formato del archivo.

## Crea el proyecto

Crea un proyecto y elimina el módulo de ejemplo y su prueba. Escribes los tuyos.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Guarda las tareas

El código de almacenamiento va en `src/store.lua`. Tiene dos funciones, `load` y `save`. Un archivo que no existe cuenta como una lista vacía. Cualquier otro fallo vuelve como `nil` y un mensaje, como describe [la convención de errores](../tour/errors.md).

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- Las tareas de `path`: una lista de tablas con `text` y `done`. Un archivo que falta es una lista vacía.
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

--- Escribe las tareas en `path`, reemplazando el archivo.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marca una tabla vacía como lista JSON, así que el archivo contiene `[]` y no `{}`. La opción `atomic` de `fs.write` escribe un archivo temporal y lo renombra sobre el anterior. Un fallo nunca deja medio archivo.

## Escribe los comandos

El comando va en `src/main.lua`. [`@std.cli`] construye los comandos a partir de una línea de uso, una descripción y una función. `<text>` es un argumento obligatorio. `<number:int>` es un argumento que debe ser un número entero.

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

`os.exit(app:run())` ejecuta el comando que nombran los argumentos, y sale con su código. La ayuda, los errores de uso y los códigos de salida vienen de `@std.cli`, así que tú no escribes ninguno.

## Prueba los comandos

En un proyecto, `luna run --` pasa los argumentos al punto de entrada, `src/main.lua`:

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

Completa el primer elemento, y luego prueba un número que no existe:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

El segundo comando sale con el código 1. El archivo `todos.json` aparece en el directorio desde el que ejecutas el comando.

## Prueba el almacenamiento

La prueba de `tests/store_test.lua` usa un directorio temporal para cada prueba, así que nunca toca tu `todos.json`. Sus hooks crean el directorio y la eliminan después.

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

Ejecuta `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Compila el binario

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

La línea `resolve` enumera los módulos que incluye el binario. Solo están los módulos de `@std` que requiere el programa. Ejecuta el binario desde cualquier directorio que deba contener `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Conceptos](../concepts/binary.md) explica qué entra en un binario.

Consulta también: [Tu primer proyecto](../start/project.md) para los archivos del proyecto, y [Un acortador de enlaces](shortener.md) para un servidor web.
