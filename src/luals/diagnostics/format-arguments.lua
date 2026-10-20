-- L1053 format-arguments: `string.format` (or `("..."):format`) with a
-- literal format that takes more values than it gets (it raises "bad
-- argument"), or a conversion Lua 5.1 does not have ("invalid option").
-- More values than it takes is L2054 (format-extra-arguments).
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local format, values = lint.format_call(call)
        if not format then return end
        local needed, bad = lint.format_conversions(format[1])
        if not needed then
            callback({start = format.start, finish = format.finish, message = lint.message("format-bad", bad)})
            return
        end
        local last = values[#values]
        local open = last and (last.type == "call" or last.type == "varargs")
        local given = #values
        if given < needed and not open then
            callback({start = call.start, finish = call.finish, message = lint.message("format-few", needed, given)})
        end
    end)
end
