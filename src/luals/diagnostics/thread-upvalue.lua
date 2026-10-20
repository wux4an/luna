-- L1051 thread-upvalue: the function of `async.thread(fn)` or
-- `pool:run(fn)` travels as bytecode to another Lua state: a local of the
-- code around it (an upvalue) is not there, and the call raises.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local vm = require("vm")

-- The functions that send their function to another state: async.thread
-- and Pool:run (not Scope:run, a task of the same state).
local THREADED = {["async.thread"] = true, ["Pool.run"] = true}

-- Whether `node` (a call's function) is one of them: by its definitions
-- in @std.async (`function Pool:run`: owner Pool, key run).
local function threaded(node)
    for _, def in ipairs(vm.getDefs(node)) do
        local uri = guide.getUri(def):gsub("%%40", "@")
        if (uri:match("/library/@std/async%.lua$") or uri:match("/async/async%.lua$")) and def.node then
            local owner, key = guide.getKeyName(def.node), guide.getKeyName(def)
            if owner and key and THREADED[owner .. "." .. key] then return true end
        end
    end
    return false
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local key = guide.getKeyName(call.node)
        if (key ~= "thread" and key ~= "run") or not threaded(call.node) then return end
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
