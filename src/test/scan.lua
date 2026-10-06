-- What `luna test` learns from a test file before running it: whether it
-- calls `test.only`. Tests run as they are declared, so the runner must
-- know beforehand to skip the others. Found on the tokens (strings and
-- comments do not count): `<name>.only` where <name> is a local assigned
-- `require("@std.test")` (or "std.test"). A call through another name is
-- not found; @std.test then runs every test and says so.
local scan = {}

-- Lua 5.1 source -> list of tokens {kind, text}: "name", "string",
-- "number" or the symbol itself; comments and spaces dropped.
function scan.tokens(source)
    local tokens, i, n = {}, 1, #source
    local function long_bracket(at)
        local eq = source:match("^%[(=*)%[", at)
        if not eq then return nil end
        local close = source:find("]" .. eq .. "]", at, true)
        return close and close + #eq + 1 or n
    end
    if source:sub(1, 1) == "#" then i = (source:find("\n", 1, true) or n) end
    while i <= n do
        local c = source:sub(i, i)
        if c:match("%s") then
            i = i + 1
        elseif source:sub(i, i + 1) == "--" then
            local stop = long_bracket(i + 2)
            i = (stop or source:find("\n", i, true) or n) + 1
        elseif c:match("[%a_]") then
            local word = source:match("^[%w_]+", i)
            tokens[#tokens + 1] = {"name", word}
            i = i + #word
        elseif c:match("%d") or (c == "." and source:sub(i + 1, i + 1):match("%d")) then
            local number = source:match("^0[xX]%x+", i) or source:match("^%d*%.?%d*[eE][%+%-]?%d+", i)
                or source:match("^%d*%.?%d*", i)
            tokens[#tokens + 1] = {"number", number}
            i = i + math.max(#number, 1)
        elseif c == '"' or c == "'" then
            local j = i + 1
            while j <= n do
                local d = source:sub(j, j)
                if d == "\\" then j = j + 2
                elseif d == c or d == "\n" then break
                else j = j + 1 end
            end
            tokens[#tokens + 1] = {"string", source:sub(i + 1, j - 1)}
            i = j + 1
        elseif c == "[" and long_bracket(i) then
            local stop = long_bracket(i)
            local eq = #source:match("^%[(=*)%[", i)
            tokens[#tokens + 1] = {"string", source:sub(i + eq + 2, stop - eq - 2)}
            i = stop + 1
        else
            local symbol = source:match("^%.%.%.", i) or source:match("^[=~<>]=", i) or source:match("^%.%.", i) or c
            tokens[#tokens + 1] = {symbol, symbol}
            i = i + #symbol
        end
    end
    return tokens
end

local MODULES = {["@std.test"] = true, ["std.test"] = true}

-- source -> whether it calls test.only (see above)
function scan.uses_only(source)
    local tokens = scan.tokens(source)
    local names = {}
    for i = 1, #tokens do
        -- local NAME = require("@std.test") | require "@std.test"
        local t = tokens
        if t[i][1] == "name" and t[i + 1] and t[i + 1][1] == "=" and t[i + 2] and t[i + 2][2] == "require" then
            local arg = t[i + 3] and (t[i + 3][1] == "(" and t[i + 4] or t[i + 3])
            if arg and arg[1] == "string" and MODULES[arg[2]] then
                names[t[i][2]] = true
            end
        end
    end
    for i = 1, #tokens - 2 do
        if tokens[i][1] == "name" and names[tokens[i][2]] and tokens[i + 1][1] == "."
            and tokens[i + 2][1] == "name" and tokens[i + 2][2] == "only" then
            return true
        end
    end
    return false
end

return scan
