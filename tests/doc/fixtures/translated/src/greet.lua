-- Greetings.
local greet = {}

--- Greets someone by name.
---
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
---@param name string who to greet
---@return string greeting
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
