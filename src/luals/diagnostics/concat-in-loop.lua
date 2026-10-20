-- L5050 concat-in-loop: `s = s .. x` in a loop copies the whole string at
-- each step (quadratic time); a table of parts and one table.concat do not.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local LOOPS = {loop = true, ["in"] = true, ["while"] = true, ["repeat"] = true}

-- The innermost loop of its own function `node` runs in, or nil.
local function loop_of(node)
    local parent = node.parent
    while parent and parent.type ~= "function" and parent.type ~= "main" do
        if LOOPS[parent.type] then return parent end
        parent = parent.parent
    end
    return nil
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceTypes(state.ast, {"setlocal", "setglobal", "setfield", "setindex"}, function(source)
        local value = source.value
        if not value or value.type ~= "binary" or not value.op or value.op.type ~= ".." then return end
        local target = lint.text(uri, source):gsub("%s+", "")
        local loop = loop_of(source)
        if lint.text(uri, value[1]):gsub("%s+", "") ~= target or not loop then return end
        -- A local made inside the loop starts again at each step: no growth.
        if source.type == "setlocal" and source.node and source.node.start > loop.start then return end
        callback({start = source.start, finish = value.finish,
            message = lint.message("concat-in-loop", lint.text(uri, source) .. " = " .. lint.text(uri, value))})
    end)
end
