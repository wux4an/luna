---
title: A todo command
order: 10
---

# A todo command

By the end you have a `todo` command. It adds, lists and completes items, and it keeps them in `todos.json` in the folder where you run it. You also have a test for the storage code and a binary in `dist/`.

The command uses [`@std.cli`] for its subcommands, [`@std.fs`] to read and write the file, and [`@std.json`] for the file's format.

## Create the project

Create a project and remove the example module and its test. You write your own.

```sh
luna init todo
cd todo
rm src/greet.lua tests/greet_test.lua
```

## Store the todos

The storage code goes in `src/store.lua`. It has two functions, `load` and `save`. A missing file counts as an empty list. Any other failure comes back as `nil` and a message, as [the error convention](../tour/errors.md) describes.

```lua no-run
-- src/store.lua
local fs = require("@std.fs")
local json = require("@std.json")

local store = {}

--- The todos in `path`: a list of tables with `text` and `done`. A missing file is an empty list.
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

--- Writes the todos to `path`, replacing the file.
---@param path string
---@param items table
---@return true? ok
---@return string? err
function store.save(path, items)
  return fs.write(path, json.encode(items, {pretty = true}), {atomic = true})
end

return store
```

`json.array()` marks an empty table as a JSON array, so the file holds `[]` and not `{}`. The `atomic` option of `fs.write` writes a temporary file and renames it over the old one. A crash never leaves half a file.

## Write the commands

The command goes in `src/main.lua`. [`@std.cli`] builds the commands from a usage line, a description and a function. `<text>` is a required argument. `<number:int>` is an argument that must be a whole number.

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

`os.exit(app:run())` runs the command that the arguments name, and exits with its code. Help, usage errors and the exit codes come from `@std.cli`, so you write none of them.

## Try the commands

In a project, `luna run --` passes the arguments to the entry point, `src/main.lua`:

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

Complete the first item, then try a number that does not exist:

```sh
luna run -- done 1
luna run -- done 9
```

```text
done: buy milk
todo done: there is no todo number 9
```

The second command exits with code 1. The file `todos.json` appears in the folder where you run the command.

## Test the storage

The test in `tests/store_test.lua` uses a temporary folder for each test, so it never touches your `todos.json`. Its hooks create the folder, and remove it afterwards.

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

Run `luna test`:

```sh
luna test
```

```text
tests/store_test.lua (0.13 s)
  ✓ store > a missing file is an empty list
  ✓ store > saves and loads the todos

2 test(s) in 1 file(s): 2 passed, 0 failed (0.1 s)
```

## Build the binary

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

The `resolve` line lists the modules the binary includes. Only the `@std` modules that the program requires are in it. Run the binary from any folder that should hold `todos.json`:

```sh
./dist/todo add "ship the binary"
./dist/todo list
```

[Concepts](../concepts/binary.md) explains what goes into a binary.

See also: [Your first project](../start/project.md) for the project files, and [A link shortener](shortener.md) for a web server.
