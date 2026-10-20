-- L2051 non-literal-require: `require(name)` of a value; `luna build` finds
-- modules on literal requires only (W0301 at build time).
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSpecialOf(state.ast, "require", function(source)
        local call = source.parent
        if not call or call.type ~= "call" or call.node ~= source then return end
        local arg = call.args and call.args[1]
        if arg and arg.type ~= "string" then
            callback({start = arg.start, finish = arg.finish, message = lint.message("non-literal-require")})
        end
    end)
end
