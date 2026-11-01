-- Greetings in several languages.
--
-- ```lua
-- greet.hello("Ada") --> "Hello, Ada!"
-- ```
local greet = {}

--- Greets someone by name.
---@since 1.2.0
---@keyword salute, hi
---@param name string who to greet
---@param lang? "en"|"es" the language (default "en")
---@return string greeting
function greet.hello(name, lang)
  if lang == "es" then return "¡Hola, " .. name .. "!" end
  return "Hello, " .. name .. "!"
end

--- The default language. See [`hello`] and [`greet.nope`].
greet.default = "en"

function greet._private() end

local function helper(x) return x * 2 end
greet.twice = helper

return greet
