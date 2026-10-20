-- L1053 format-arguments: `string.format` (or `("..."):format`) with a
-- literal format whose conversions do not match the values given, or a
-- conversion Lua 5.1 does not have (it raises "invalid option").
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local CONVERSIONS = "cdiouxXeEfgGqs"

-- The number of values a format takes, or nil and the bad conversion.
local function conversions(format)
    local count, i = 0, 1
    while true do
        local at = format:find("%", i, true)
        if not at then return count end
        if format:sub(at + 1, at + 1) == "%" then
            i = at + 2
        else
            local spec, conv = format:match("^(%%[-+ #0]*%d*%.?%d*)(.?)", at)
            if conv == "" or not CONVERSIONS:find(conv, 1, true) then return nil, spec .. conv end
            count = count + 1
            i = at + #spec + 1
        end
    end
end

-- The literal format and the values of a call, or nil.
local function format_call(call)
    local node = call.node
    if not node then return nil end
    if node.type == "getmethod" and guide.getKeyName(node) == "format" then
        local receiver = node.node
        if receiver and receiver.type == "paren" then receiver = receiver.exp end
        if receiver and receiver.type == "string" then return receiver, lint.args(call) end
    elseif node.type == "getfield" and guide.getKeyName(node) == "format" and node.node
        and node.node.type == "getglobal" and node.node[1] == "string" then
        local args = lint.args(call)
        if args[1] and args[1].type == "string" then
            return args[1], {select(2, table.unpack(args))}
        end
    end
    return nil
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local format, values = format_call(call)
        if not format then return end
        local needed, bad = conversions(format[1])
        if not needed then
            callback({start = format.start, finish = format.finish, message = lint.message("format-bad", bad)})
            return
        end
        local last = values[#values]
        local open = last and (last.type == "call" or last.type == "varargs")
        local given = #values
        if given > needed or (given < needed and not open) then
            callback({start = call.start, finish = call.finish, message = lint.message("format-few", needed, given)})
        end
    end)
end
