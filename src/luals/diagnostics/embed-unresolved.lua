-- L1052 embed-unresolved: `luna build` embeds what `embed.files(...)` and
-- `embed.file(...)` name only when the arguments are literal strings and
-- `embed` is a local (or upvalue) holding a literal
-- `require("@std.embed")`, or the call is chained on it; otherwise the
-- binary has nothing to give at run time.
local files = require("files")
local guide = require("parser.guide")
local lint = require("luna.lint")

local NAMES = {files = true, file = true}

-- Whether `node` is `require("@std.embed")` (or `std.embed`) with a literal.
local function is_require(node)
    if node and node.type == "select" then node = node.vararg end
    if not node or node.type ~= "call" or not node.node or node.node.special ~= "require" then return false end
    local arg = node.args and node.args[1]
    return arg and arg.type == "string" and (arg[1] == "@std.embed" or arg[1] == "std.embed")
end

return function(uri, callback)
    local state = files.getState(uri)
    if not state then return end
    guide.eachSourceType(state.ast, "call", function(call)
        local node = call.node
        if not node or node.type ~= "getfield" or not NAMES[guide.getKeyName(node) or ""] then return end
        if lint.std_file(node) ~= "embed.lua" then return end
        local receiver = node.node
        local bound = is_require(receiver) or (receiver.type == "getlocal" and receiver.node
            and is_require(receiver.node.value))
        if not bound then
            callback({start = node.start, finish = node.finish,
                message = lint.message("embed-not-local", "embed." .. guide.getKeyName(node))})
            return
        end
        for _, arg in ipairs(lint.args(call)) do
            if arg.type ~= "string" then
                callback({start = arg.start, finish = arg.finish, message = lint.message("embed-unresolved")})
            end
        end
    end)
end
