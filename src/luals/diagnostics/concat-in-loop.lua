-- L5050 concat-in-loop: `s = s .. x` in a loop copies the whole string at
-- each step (quadratic time); a table of parts and one table.concat do not.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local LOOPS = {loop = true, ["in"] = true, ["while"] = true, ["repeat"] = true}

-- Whether `node` runs in a loop of its own function.
local function in_loop(node)
    local parent = node.parent
    while parent and parent.type ~= "function" and parent.type ~= "main" do
        if LOOPS[parent.type] then return true end
        parent = parent.parent
    end
    return false
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceTypes(state.ast, {"setlocal", "setglobal", "setfield", "setindex"}, function(source)
        local value = source.value
        if not value or value.type ~= "binary" or not value.op or value.op.type ~= ".." then return end
        local target = lint.text(uri, source):gsub("%s+", "")
        if lint.text(uri, value[1]):gsub("%s+", "") ~= target or not in_loop(source) then return end
        callback({start = source.start, finish = value.finish,
            message = lint.message("concat-in-loop", lint.text(uri, source) .. " = " .. lint.text(uri, value))})
    end)
end
