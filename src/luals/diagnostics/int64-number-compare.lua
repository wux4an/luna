-- L1054 int64-number-compare: Lua 5.1 never compares a userdata with a number:
-- `x < 10` raises for an int64, and `x == 10` is always false.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")
local vm = require("vm")

local ORDER = {["<"] = true, ["<="] = true, [">"] = true, [">="] = true}
local EQUAL = {["=="] = "false", ["~="] = "true"}

local function is_int64(uri, node)
    return vm.getInfer(node):view(uri):find("std.int64.value", 1, true) ~= nil
end

local function is_number(uri, node)
    if node.type == "integer" or node.type == "number" then return true end
    local view = vm.getInfer(node):view(uri)
    return view == "integer" or view == "number"
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "binary", function(source)
        local op = source.op and source.op.type
        if not ORDER[op] and not EQUAL[op] then return end
        local a, b = source[1], source[2]
        if not a or not b then return end
        if (is_int64(uri, a) and is_number(uri, b)) or (is_number(uri, a) and is_int64(uri, b)) then
            local text = lint.text(uri, source)
            callback({start = source.start, finish = source.finish, message = ORDER[op]
                and lint.message("int64-number-compare", text) or lint.message("int64-equal", text, EQUAL[op])})
        end
    end)
end
