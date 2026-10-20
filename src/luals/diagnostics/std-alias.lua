-- L3050 std-alias: `require("std.x")` works (the runtime aliases it), but
-- `@std.x` is the name: one spelling per module.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSpecialOf(state.ast, "require", function(source)
        local call = source.parent
        local arg = call and call.type == "call" and call.args and call.args[1]
        if not arg or arg.type ~= "string" then return end
        local name = arg[1]:match("^std%.(.+)$")
        if name and lint.std_exists(name) then
            callback({start = arg.start, finish = arg.finish, message = lint.message("std-alias", arg[1], name),
                data = {fix = (lint.text(uri, arg):gsub("std%.", "@std.", 1))}})
        end
    end)
end
