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
            -- Fixed only alone (`local x = nil`): `local a, b = nil, 1`
            -- and `local x = nil, 2` keep their value list.
            local text = lint.text(uri, {start = source.start, finish = value.finish})
            local alone = text:match("^[%w_]+%s*=%s*nil$") and not lint.rest_of_line(uri, value):match("^%s*,")
            callback({start = source.start, finish = value.finish, message = lint.message("redundant-nil"),
                data = alone and {fix = source[1], text = text} or nil})
        end
    end)
end
