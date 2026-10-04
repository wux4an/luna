-- @std.shlex: split command lines into words and quote words, the way a
-- POSIX shell reads them, without running a shell
-- (docs/specs/std-shlex.md). No expansion of any kind: `$VAR`, globs and
-- `~` stay literal.

---@class std.shlex
local shlex = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- Characters a backslash escapes inside double quotes.
local DOUBLE_ESCAPES = {['"'] = true, ["\\"] = true, ["$"] = true, ["`"] = true}
local BLANK = {[" "] = true, ["\t"] = true, ["\n"] = true}

--- The words of a command line, split with POSIX shell quoting: single
--- quotes are literal, double quotes keep `\"`, `\\`, `` \` ``, `\$` and
--- `\<newline>` escapes, and a backslash outside quotes escapes the next
--- character. `opts.comments` drops `#` comments (a `#` that starts a
--- word, to the end of the line). An unterminated quote or a trailing
--- backslash is `nil, message, "invalid"` with the position.
---
--- ```lua
--- shlex.split([[cc -o "my app" main.c]])  --> {"cc", "-o", "my app", "main.c"}
--- ```
---@param s string
---@param opts? {comments?: boolean}
---@return string[]? words
---@return string? message
---@return string? code
function shlex.split(s, opts)
    check_string(s, 1, "split")
    local comments = opts and opts.comments
    local words, word, in_word = {}, {}, false
    local i, n = 1, #s
    local function finish()
        if in_word then words[#words + 1] = table.concat(word) end
        word, in_word = {}, false
    end
    while i <= n do
        local c = s:sub(i, i)
        if BLANK[c] then
            finish()
            i = i + 1
        elseif c == "#" and comments and not in_word then
            local newline = s:find("\n", i, true)
            i = newline and newline + 1 or n + 1
        elseif c == "\\" then
            if i == n then
                return nil, ("shlex.split: trailing backslash at position %d"):format(i), "invalid"
            end
            local next_ = s:sub(i + 1, i + 1)
            if next_ ~= "\n" then
                word[#word + 1] = next_
                in_word = true
            end
            i = i + 2
        elseif c == "'" then
            local close = s:find("'", i + 1, true)
            if not close then
                return nil, ("shlex.split: unterminated single quote at position %d"):format(i), "invalid"
            end
            word[#word + 1] = s:sub(i + 1, close - 1)
            in_word = true
            i = close + 1
        elseif c == '"' then
            local start = i
            i = i + 1
            in_word = true
            while true do
                if i > n then
                    return nil, ("shlex.split: unterminated double quote at position %d"):format(start), "invalid"
                end
                local d = s:sub(i, i)
                if d == '"' then
                    i = i + 1
                    break
                elseif d == "\\" and i < n and (DOUBLE_ESCAPES[s:sub(i + 1, i + 1)] or s:sub(i + 1, i + 1) == "\n") then
                    if s:sub(i + 1, i + 1) ~= "\n" then word[#word + 1] = s:sub(i + 1, i + 1) end
                    i = i + 2
                else
                    word[#word + 1] = d
                    i = i + 1
                end
            end
        else
            word[#word + 1] = c
            in_word = true
            i = i + 1
        end
    end
    finish()
    return words
end

--- The word unchanged when it has only safe characters (letters, digits,
--- `@%+=:,./_-`), else single-quoted so a shell reads it back unchanged.
---
--- ```lua
--- shlex.quote("it's")  --> [['it'"'"'s']]
--- ```
---@param word string
---@return string
function shlex.quote(word)
    check_string(word, 1, "quote")
    if word ~= "" and not word:find("[^%w@%%+=:,./_%-]") then return word end
    return "'" .. word:gsub("'", [['"'"']]) .. "'"
end

--- The words quoted and joined by spaces: `shlex.split(shlex.join(words))`
--- gives `words` back.
---
--- ```lua
--- shlex.join({"echo", "a b", "$HOME"})  --> [[echo 'a b' '$HOME']]
--- ```
---@param words string[]
---@return string
function shlex.join(words)
    if type(words) ~= "table" then error("bad argument #1 to 'join' (table expected)", 2) end
    local out = {}
    for i, word in ipairs(words) do
        if type(word) ~= "string" then
            error(("bad argument #1 to 'join' (string expected at index %d, got %s)"):format(i, type(word)), 2)
        end
        out[i] = shlex.quote(word)
    end
    return table.concat(out, " ")
end

return shlex
