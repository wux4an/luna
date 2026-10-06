-- @std.peg: parsing expression grammars (docs/specs/std-peg.md): LPeg 1.1
-- (the core @std.peg.native, LPeg's C unchanged) with its API as it is,
-- and LPeg's `re` module as `peg.re`.
local core = require("@std.peg.native")

---@class std.peg
---@field version string
---@field re {compile: function, match: function, find: function, gsub: function, updatelocale: function}
local peg = core

-- re.lua runs in its own environment: its `require("lpeg")` is this core
-- and what it writes to globals (_ENV, _G.re) stays there.
local source = core.re_source
core.re_source = nil
local chunk = assert(loadstring(source, "=lpeg/re.lua"))
local sandbox = {}
sandbox._G = sandbox
setmetatable(sandbox, {__index = function(_, key)
    if key == "require" then
        return function(name)
            if name ~= "lpeg" then error("re.lua requires only lpeg", 2) end
            return core
        end
    end
    return _G[key]
end})
setfenv(chunk, sandbox)
peg.re = chunk()

return peg
