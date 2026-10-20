-- E00xx (any command) and E03xx: modules (`luna build`'s resolution, and
-- `require` at run time). W03xx: warnings about modules.
return {
    {
        code = "E0001", name = "file-system",
        summary = "luna could not read or write a file it needs",
        explain = [===[
A file or a directory luna works with could not be read, written,
created or renamed: a missing directory, a permission, a full disk. The
message names the path and the system's reason.

```lua
-- luna build -o /root/app main.lua
-- error[E0001]: /root/.app.luna-123: permission denied
```

Fix the path or its permissions, or write somewhere else:

```lua
-- luna build -o dist/app main.lua
```
]===],
    },
    {
        code = "E0002", name = "process-failed",
        summary = "luna could not start a process it needs",
        explain = [===[
luna starts itself again for some work (`luna run --watch` runs the
program in a child, `luna test` one child per file); starting it failed:
too many processes, no memory, an executable that moved.

```lua
-- luna run --watch app.lua   (with the process limit reached)
```

Free resources (or raise the limit) and run it again:

```lua
-- ulimit -u 4096
```
]===],
    },
    {
        code = "E0301", name = "module-not-found",
        summary = "a required module is in none of the places luna looks",
        explain = [===[
`require("name")` looks next to the entry (`<entry dir>/name.lua`) and in
its `lib/` (`lib/name.lua`); dots are directories (`a.b` is `a/b.lua`).
Nothing else is searched: no system paths, no C modules, so a program
finds the same modules in `luna run` and in its binary.

```lua
local util = require("utils") -- the file is lib/util.lua
```

Require the module by the name of its file:

```lua
local util = require("util")
```
]===],
    },
    {
        code = "E0302", name = "unknown-std-module",
        summary = "`@std.x` names no module of the standard library",
        explain = [===[
The standard library's modules are `@std.<name>` (`std.<name>` is an
alias). The name is misspelled, or the module does not exist.

```lua
local json = require("@std.jsn")
```

Use the module's name (the message suggests the closest one):

```lua
local json = require("@std.json")
```
]===],
    },
    {
        code = "E0303", name = "std-internal-module",
        summary = "a program requires an internal part of `@std`",
        explain = [===[
`@std.<x>.native` and `@std.<x>.internal.<y>` are parts of a module, for
`@std`'s own code: their names and contents change without notice.

```lua
local core = require("@std.fs.native")
```

Use the module's public API:

```lua
local fs = require("@std.fs")
```
]===],
    },
    {
        code = "E0304", name = "luna-only-module",
        summary = "a `luna.*` module in a program that is built",
        explain = [===[
`luna.internal` and `luna.cmd.*` exist inside luna (for testing luna's
own pipeline with `luna run`); they never go into a binary and are not
an API.

```lua
local internal = require("luna.internal")
```

Use `@std` instead (files: `@std.fs`; processes: `@std.process`):

```lua
local fs = require("@std.fs")
```
]===],
    },
    {
        code = "E0305", name = "module-load-loop",
        summary = "a module required itself, directly or through others",
        explain = [===[
Lua found a module that was still loading: `a` requires `b`, which
requires `a` before `a` returned.

```lua
-- a.lua
local b = require("b")
-- b.lua
local a = require("a")
```

Move what both need into a third module, or require lazily inside the
function that needs it:

```lua
-- b.lua
local function f() return require("a").value end
```
]===],
    },
    {
        code = "E0306", name = "unreadable-module",
        summary = "a module's file exists but cannot be read",
        explain = [===[
luna found the file of a module (or of the entry) but could not read it:
a permission, or a directory where a file was expected.

```lua
-- chmod 000 lib/util.lua
local util = require("util")
```

Make the file readable:

```lua
-- chmod 644 lib/util.lua
```
]===],
    },
    {
        code = "W0301", name = "dynamic-require",
        summary = "a require whose name is not a literal string",
        explain = [===[
`luna build` finds modules by the literal names given to `require`: a
name built at run time cannot be followed, so the module is not in the
binary, and the call fails there (it works under `luna run`, which reads
files).

```lua
local name = "plugins." .. kind
local plugin = require(name)
```

Require each possible module by its name, and choose between them:

```lua
local plugins = {csv = require("plugins.csv"), json = require("plugins.json")}
local plugin = plugins[kind]
```
]===],
    },
}
