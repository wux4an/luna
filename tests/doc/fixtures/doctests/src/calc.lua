-- Arithmetic for the doctests.
--
-- ```lua
-- calc.add(1, 2) --> 3
-- ```
local calc = {}

--- Adds two numbers.
---
--- ```lua
--- calc.add(2, 2)  --> 4
--- local t = calc.pair(1, 2)  --> {1, 2}
--- t[2] --> 2
--- calc.pair(
---   3, 4)  --> {3, 4}
--- # local hidden = calc.add(1, 1)
--- hidden --> 2
--- calc.add(1, 1) --> 2 (prose after the value is not checked)
--- calc.add(1, 1) --> ...
--- ```
---@param a number
---@param b number
---@return number
function calc.add(a, b) return a + b end

--- A pair.
---
--- ```lua
--- calc.pair("a", "b") --> {"a", "b"}
--- ```
---@example examples/pair.lua
---@param a any
---@param b any
---@return any[]
function calc.pair(a, b) return { a, b } end

--- Divides; raises on zero.
---
--- ```lua
--- calc.div(6, 3) --> 2
--- calc.div(1, 0) --> error: division by zero
--- calc.div(1, 0) --> error: division...
--- ```
---
--- ```lua should-raise
--- calc.div(1, 0)
--- ```
---
--- ```lua no-run
--- calc.div(io.read("n"), 1)
--- ```
---
--- ```lua ignore
--- this is not Lua
--- ```
---@param a number
---@param b number
---@return number
function calc.div(a, b)
  if b == 0 then error("division by zero", 2) end
  return a / b
end

return calc
