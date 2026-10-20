-- L2053 self-assignment: `x = x` or `t.k = t.k` does nothing: usually
-- another name was meant.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

-- Variables only: `t.k = t.k` is an idiom (it copies what a metatable's
-- __index gives into the table itself).
local SETS = {"setlocal", "setglobal"}

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceTypes(state.ast, SETS, function(source)
        local value = source.value
        if not value or value.type ~= source.type:gsub("^set", "get") then return end
        local target = lint.text(uri, source):gsub("%s+", "")
        if target ~= "" and target == lint.text(uri, value):gsub("%s+", "") then
            callback({start = source.start, finish = value.finish, message = lint.message("self-assignment", target)})
        end
    end)
end
