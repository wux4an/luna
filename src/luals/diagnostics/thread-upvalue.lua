-- L1051 thread-upvalue: the function of `async.thread(fn)` or
-- `pool:run(fn)` travels as bytecode to another Lua state: a local of the
-- code around it (an upvalue) is not there, and the call raises.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local NAMES = {thread = true, run = true}

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        if not NAMES[guide.getKeyName(call.node) or ""] or lint.std_file(call.node) ~= "async.lua" then return end
        local fn = lint.args(call)[1]
        if fn and fn.type == "getlocal" and fn.node and fn.node.value and fn.node.value.type == "function" then
            fn = fn.node.value
        end
        if not fn or fn.type ~= "function" then return end
        guide.eachSourceTypes(fn, {"getlocal", "setlocal"}, function(ref)
            local loc = ref.node
            if loc and loc.start >= 0 and (loc.start < fn.start or loc.start > fn.finish) then
                callback({start = ref.start, finish = ref.finish, message = lint.message("thread-upvalue", ref[1])})
            end
        end)
    end)
end
