local M = {
  literal = 1, --! L8050
  --- Documented in the table.
  documented = 2,
}

function M.undocumented() end --! L8050

--- Documented.
function M.documented() end

---@param x integer
function M.annotations_only(x) end --! L8050

M.value = 1 --! L8050

function M._private() end

---@private
function M.marked() end

local function helper() end
M.helper = helper --! L8050

return M
