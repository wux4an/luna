-- @std.sqlite: SQLite, a synchronous driver (docs/specs/std-sqlite.md):
-- connections with safe defaults, values bound and never pasted, rows as
-- tables, transactions that cannot be left half done or open. A Lua API
-- over a native core (@std.sqlite.native) around SQLite's amalgamation.
local core = require("@std.sqlite.native")

---@class std.sqlite
local sqlite = {}

---SQLite's version (`"3.54.0"`).
---
---```lua
---print(sqlite.version())
---```
---@return string
function sqlite.version()
    return core.version()
end

return sqlite
