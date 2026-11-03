---
title: Modules and require
order: 60
---

# Modules and require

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

Save it next to your script. The script loads it with `require("greet")`, which means the file `greet.lua`. A dot in the name is a folder: `require("util.text")` loads `util/text.lua`. Luna looks in the folder of the script and in its `lib/` folder.

In a project made by [`luna init`](../start/project.md), `src/main.lua` loads `src/greet.lua` the same way, because both files are in `src/`.

## Loading only once

The second `require` of a name does not run the file again. It returns the table the first call made:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Standard modules

The modules that come with luna are named `@std.<name>`. The name `std.<name>` is an alias for the same module, so both forms return one table:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

These pages write standard modules as [`@std.json`] or [`@std.fs`]. Every module has its own page in the [standard library](../std/index.md).

Next: [Metatables and objects](objects.md).
