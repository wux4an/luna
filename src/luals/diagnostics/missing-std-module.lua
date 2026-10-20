-- L1050 missing-std-module: `require("@std.x")` (or `std.x`) of a module
-- @std does not have; at run time it is E0302.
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
        local name = arg[1]:match("^@std%.(.+)$") or arg[1]:match("^std%.(.+)$")
        -- A core or an internal part exists but is @std's own (E0303 at
        -- build time): not this lint's.
        local internal = name and (("." .. name .. "."):find(".native.", 1, true)
            or ("." .. name .. "."):find(".internal.", 1, true))
        if name and not internal and not lint.std_exists(name) then
            callback({start = arg.start, finish = arg.finish, message = lint.message("missing-std-module", name)})
        end
    end)
end
