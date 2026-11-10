---
title: Modules and require
order: 80
---

# Modules and require

By the end of this page you can split a program into files, know where luna looks for them, use the modules that come with luna, and run code in its own environment.

## A module is a file that returns a value

A module is a Lua file that returns a value, usually a table of functions. `require` loads a module by name, runs it once and keeps the result. This file is a module:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Save it next to your script. The script loads it with `require("greet")`, which means the file `greet.lua`:

```lua no-run
local greet = require("greet")
print(greet.hello("Ada")) --> Hello, Ada!
```

Everything the file declares as `local` stays private. Only the returned table is public. Do not create global variables in a module.

## Where luna looks

A dot in the name is a folder: `require("util.text")` loads `util/text.lua`. In `luna run`, luna looks in the folder of the script and in its `lib/` folder. Nothing else on the disk is searched. The search starts from the script, not from your working folder.

In a project made by [`luna init`](../start/project.md), `src/main.lua` loads `src/greet.lua` the same way, because both files are in `src/`. `luna test` adds the same folder, so a test in `tests/` can load `src/greet.lua`. [Projects and roots](../concepts/roots.md) has the details.

When luna cannot find a module, `require` raises an error that lists the places it tried:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Loading only once

The first `require` of a name runs the file and stores what it returns in `package.loaded`. Later calls return the stored value without running the file:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

local first = require("settings")
local second = require("settings")
first == second --> true
loads --> 1
package.loaded["settings"] == first --> true
```

`package.preload` holds loader functions that run before any file search. A module that returns nothing is stored as `true`. Two modules that require each other in a loop get an error or an unfinished table: move the shared code to a third module.

## Standard modules

The modules that come with luna are named `@std.<name>`. The name `std.<name>` is an alias for the same module, so both forms return one table:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

These pages write standard modules as [`@std.json`] or [`@std.fs`]. Every module has its own page in the [standard library](../std/index.md). In a binary made by `luna build`, the modules are inside the binary and nothing is read from the disk.

## Running code from a string

`loadstring(text, name)` compiles text and returns a function, or `nil` and a message. `loadfile(path)` does the same for a file, and `dofile(path)` also runs it:

```lua
local add = assert(loadstring("return 1 + 2", "=calc"))
add() --> 3

local broken, message = loadstring("return +", "=calc")
broken --> nil
message:find("calc:1:", 1, true) --> 1, 7
```

## Environments

In Lua 5.1, every function has an environment: the table where its global names live. By default it is `_G`. `setfenv(f, env)` changes the environment of `f`, and `getfenv(f)` reads it. The code of `f` then sees `env` as its globals, which is the way to run code in a sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

An empty environment hides every function, even `print`. Copy the names you want to allow into `env`.

Lua 5.1 also has a function `module(name, ...)` that makes a module with its own environment. Do not use it: it creates global variables, and later versions of Lua removed it. Return a table, as shown above.

Next: [Metatables and objects](objects.md).
