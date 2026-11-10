---
title: Modules and require
order: 80
---

# Modules and require

By the end of this page you can split a program into files, know where luna looks for them, and run code in its own environment.

## A module is a file that returns a value

A module is a Lua file that returns a value, usually a table of functions. Locals stay private; only the returned table is public. Do not create globals in a module.

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Save it next to your script and load it with `require("greet")`. A dot in the name is a folder: `require("util.text")` loads `util/text.lua`.

## Where luna looks

In `luna run`, luna looks in the folder of the script and in its `lib/` folder, and nowhere else on the disk. The search starts from the script, not from your working folder. In a project made by [`luna init`](../start/project.md), `src/main.lua` loads `src/greet.lua` the same way, and `luna test` adds the same folder. [Projects and roots](../concepts/roots.md) has the details. A missing module raises an error that lists the places tried:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Loading only once

The first `require` runs the file and stores its result in `package.loaded`. Later calls return the stored value. `package.preload` holds loader functions that run before any file search. A module that returns nothing is stored as `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Two modules that require each other in a loop get an unfinished table: move the shared code to a third module.

## Standard modules

The modules that come with luna are `@std.<name>`, and `std.<name>` is an alias for the same module. In a binary made by `luna build`, they are inside the binary. Every module has a page in the [standard library](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Code from strings and environments

`loadstring(text, name)` compiles text and returns a function, or `nil` and a message. `loadfile` does the same for a file, and `dofile` also runs it. In Lua 5.1 every function has an environment, the table where its global names live (by default `_G`). `setfenv(f, env)` changes it and `getfenv(f)` reads it, which is how you run code in a sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

An empty environment hides every function, even `print`: copy the names you allow into it. The Lua 5.1 function `module(name, ...)` creates globals and later versions removed it. Return a table instead.

Next: [Metatables and objects](objects.md).
