-- The order `luna task` runs tasks in (internals/specs/luna-task.md): pure,
-- names in, a list out. The tasks come from luna.cmd.lib.config, which has
-- already refused unknown `depends` and cycles.
local text = require("@std.text")
local t = require("luna.cmd.lib.i18n")

local plan = {}

---The task whose name is the closest to `name` (at most 2 edits away), or nil.
---@param tasks table<string, table>
---@param name string
---@return string?
function plan.suggest(tasks, name)
  local names = {}
  for candidate in pairs(tasks) do names[#names + 1] = candidate end
  table.sort(names)
  local best, best_distance = nil, 3
  for _, candidate in ipairs(names) do
    local distance = text.levenshtein(name, candidate)
    if distance and distance < best_distance then best, best_distance = candidate, distance end
  end
  return best
end

---The tasks to run for `names`: each one's `depends` first (depth first,
---in the order written), then the task; every task once across all the
---names, which are taken in the order given.
---@param tasks table<string, {depends: string[]}>
---@param names string[]
---@return string[]? order
---@return string? message when a name is not a task
---@return string? code E1001
function plan.order(tasks, names)
  for _, name in ipairs(names) do
    if not tasks[name] then
      local hint = plan.suggest(tasks, name)
      return nil,
        t("no task named {name}", { name = name }) .. (hint and t(" (did you mean {name}?)", { name = hint }) or ""),
        "E1001"
    end
  end
  local order, state = {}, {}
  local function visit(name)
    if state[name] == "done" then return end
    if state[name] == "visiting" then error("task cycle at " .. name, 0) end
    state[name] = "visiting"
    for _, dep in ipairs(tasks[name].depends) do visit(dep) end
    state[name] = "done"
    order[#order + 1] = name
  end
  for _, name in ipairs(names) do visit(name) end
  return order
end

return plan
