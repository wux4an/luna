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
            -- Fixed when the literal is written plainly ("std.x", 'std.x'),
            -- not with escapes or as a long string.
            local raw = lint.text(uri, arg)
            local plain = raw:match("^[\"']std%.") ~= nil
            callback({start = arg.start, finish = arg.finish, message = lint.message("std-alias", arg[1], name),
                data = plain and {fix = (raw:gsub("std%.", "@std.", 1)), text = raw} or nil})
        end
    end)
end
