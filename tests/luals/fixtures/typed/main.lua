-- A planted type error: LuaLS must report param-type-mismatch on line 5.
---@param n integer
local function double(n) return n * 2 end

print(double("two"))
