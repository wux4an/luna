-- L2052 pcall-of-call: `pcall(f(x))` calls `f` before pcall runs, so its
-- error is not caught; `pcall(f, x)` is meant. A call that returns a
-- function (`pcall(make())`) is fine.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")
local vm = require("vm")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    for _, name in ipairs({"pcall", "xpcall"}) do
        guide.eachSpecialOf(state.ast, name, function(source)
            local call = source.parent
            if not call or call.type ~= "call" or call.node ~= source then return end
            local arg = call.args and call.args[1]
            if arg and arg.type == "call" and not vm.getInfer(arg):hasFunction(uri) then
                callback({start = arg.start, finish = arg.finish,
                    message = lint.message("pcall-of-call", lint.text(uri, arg))})
            end
        end)
    end
end
