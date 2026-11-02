-- Examples that are wrong on purpose.
local broken = {}

--- Gives 1.
---
--- ```lua
--- broken.one() --> 2
--- ```
---
--- ```lua
--- broken.boom()
--- ```
---
--- ```lua should-raise
--- broken.one()
--- ```
---
--- ```lua
--- broken.one() --> error: nope
--- ```
---@return integer
function broken.one() return 1 end

--- Raises.
function broken.boom() error("boom") end

return broken
