-- luna's plugin for LuaLS (docs/specs/luals.md), installed as
-- lib/luna/tools/luals/luna/plugin.lua and run inside LuaLS, not luna.
-- `require("std.x")` is `require("@std.x")`, as luna's runtime aliases it;
-- `@std.x` itself resolves from the library next to this file
-- (luna/library/@std/x.lua). Internal parts have no `std.` alias.
local furi = require("file-uri")

local here = debug.getinfo(1, "S").source:sub(2):match("^(.*)/[^/]*$")
local LIBRARY = here .. "/library"

---@diagnostic disable-next-line: lowercase-global
function ResolveRequire(_, name)
    local module = name:match("^std%.(.+)$")
    -- Names only (a.b.c), and never an internal part: those have no std.
    -- alias (only @std code may require them, as @std.x.internal.y).
    if not module or not module:match("^[%w_]+$") and not module:match("^[%w_]+%.[%w_.]*[%w_]$")
        or module:find("..", 1, true) or ("." .. module .. "."):find(".internal.", 1, true) then
        return nil
    end
    local file = LIBRARY .. "/@std/" .. module:gsub("%.", "/") .. ".lua"
    local handle = io.open(file, "rb")
    if not handle then return nil end
    handle:close()
    return {furi.encode(file)}
end
