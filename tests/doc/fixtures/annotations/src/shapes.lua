-- Shapes.
local shapes = {}

---@alias shapes.mode
---| "fast" # Go fast
---| "slow" # Take your time

---@enum shapes.color
shapes.color = {
  --- The red one.
  red = 1,
  green = 2,
}

---@class shapes.vec
---@operator add(shapes.vec): shapes.vec
local vec = {}

--- Identity.
---@generic T
---@version 5.1, JIT
---@param x T
---@return T
---@overload fun(): nil
---@example examples/id.lua
function shapes.id(x) return x end

shapes.sub = {}

--- Runs it.
function shapes.sub.run() end

return shapes
