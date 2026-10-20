-- L4051 bool-comparison: `x == true` is `x`, `x == false` is `not x`,
-- when `x` is a boolean (never nil: then `== false` and `not` differ).
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")
local vm = require("vm")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "binary", function(source)
        local op = source.op and source.op.type
        if op ~= "==" and op ~= "~=" then return end
        local literal, other = source[2], source[1]
        if literal and literal.type ~= "boolean" then literal, other = source[1], source[2] end
        if not literal or literal.type ~= "boolean" or not other or other.type == "boolean" then return end
        if vm.getInfer(other):view(uri) ~= "boolean" then return end
        local positive = (literal[1] == true) == (op == "==")
        local text = lint.text(uri, other)
        local better = positive and text or (other.type:match("^get") and "not " .. text or "not (" .. text .. ")")
        callback({start = source.start, finish = source.finish,
            message = lint.message("bool-comparison", tostring(literal[1]), better)})
    end)
end
