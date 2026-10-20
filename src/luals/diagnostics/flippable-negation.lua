-- L4050 flippable-negation: `not (a == b)` is `a ~= b`, and
-- `not (a ~= b)` is `a == b`.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local FLIP = {["=="] = "~=", ["~="] = "=="}

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "unary", function(source)
        if not source.op or source.op.type ~= "not" then return end
        local inner = source[1]
        if not inner or inner.type ~= "paren" or not inner.exp or inner.exp.type ~= "binary" then return end
        local binary = inner.exp
        local flipped = FLIP[binary.op and binary.op.type]
        if not flipped then return end
        local better = ("%s %s %s"):format(lint.text(uri, binary[1]), flipped, lint.text(uri, binary[2]))
        callback({start = source.start, finish = source.finish,
            message = lint.message("flippable-negation", lint.text(uri, source), better)})
    end)
end
