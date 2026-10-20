-- L2052 pcall-of-call: `pcall(f(x))` calls `f` before pcall runs, so its
-- error is not caught; `pcall(f, x)` is meant. A call that returns a
-- function (`pcall(make())`) is fine.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")
local vm = require("vm")

-- What the call gives when it is reported: a value that cannot be called,
-- or one of no known type (the usual `pcall(f(x))`). A function, a table
-- or a class (it may have __call) are fine.
local NOT_CALLABLE = {string = true, number = true, integer = true, boolean = true, ["nil"] = true,
    ["string?"] = true, ["number?"] = true, ["integer?"] = true, ["boolean?"] = true, any = true, unknown = true}

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    for _, name in ipairs({"pcall", "xpcall"}) do
        guide.eachSpecialOf(state.ast, name, function(source)
            local call = source.parent
            if not call or call.type ~= "call" or call.node ~= source then return end
            local arg = call.args and call.args[1]
            if arg and arg.type == "call" and NOT_CALLABLE[vm.getInfer(arg):view(uri)] then
                callback({start = arg.start, finish = arg.finish,
                    message = lint.message("pcall-of-call", lint.text(uri, arg))})
            end
        end)
    end
end
