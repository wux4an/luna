-- L2054 format-extra-arguments: `string.format` (or `("..."):format`) with
-- a literal format that takes fewer values than it gets: Lua 5.1 drops the
-- extra ones without a word, usually a conversion left out.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local format, values = lint.format_call(call)
        if not format then return end
        local needed = lint.format_conversions(format[1])
        local last = values[#values]
        -- The last value may be a call or `...`: what it adds is unknown.
        local given = #values - ((last and (last.type == "call" or last.type == "varargs")) and 1 or 0)
        if needed and given > needed then
            callback({start = call.start, finish = call.finish, message = lint.message("format-many", needed, #values)})
        end
    end)
end
