-- L3051 redundant-nil: `local x = nil` is `local x`.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "local", function(source)
        local value = source.value
        if value and value.type == "nil" and not source.attrs then
            callback({start = source.start, finish = value.finish, message = lint.message("redundant-nil")})
        end
    end)
end
