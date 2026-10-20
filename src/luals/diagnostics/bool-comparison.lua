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
        -- Fixed only as a whole condition (if, elseif, while, until): there
        -- a boolean that may be nil reads the same both ways, and nothing
        -- follows on its line but a keyword.
        local parent = source.parent
        local safe = parent and parent.filter == source
        callback({start = source.start, finish = source.finish,
            message = lint.message("bool-comparison", tostring(literal[1]), better),
            data = safe and {fix = better, text = lint.text(uri, source)} or nil})
    end)
end
