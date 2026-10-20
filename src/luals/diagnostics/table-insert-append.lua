-- L5051 table-insert-append: `table.insert(t, v)` appends through a
-- function call; `t[#t + 1] = v` does it without one.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local node = call.node
        if not node or node.type ~= "getfield" or guide.getKeyName(node) ~= "insert" or not node.node
            or node.node.type ~= "getglobal" or node.node[1] ~= "table" then
            return
        end
        if not guide.isBlockType(call.parent) then return end
        local args = lint.args(call)
        if #args ~= 2 or args[2].type == "call" or args[2].type == "varargs" then return end
        local t = lint.text(uri, args[1])
        if not t:match("^[%w_.]+$") then return end
        local better = ("%s[#%s + 1] = %s"):format(t, t, lint.text(uri, args[2]))
        -- No fix: table.insert sets with rawset (no __newindex) and reads
        -- the length after the value is computed; the assignment does
        -- neither, so only a reader can tell whether they are the same.
        callback({start = call.start, finish = call.finish,
            message = lint.message("table-insert-append", lint.text(uri, call), better)})
    end)
end
