-- A Lua error message -> its code (docs/specs/luna-lint.md): Lua 5.1's
-- messages are fixed (llex.c, lparser.c, ldebug.c, ldo.c, lauxlib.c,
-- lstrlib.c, liolib.c) and luna's own are known; a message no rule knows
-- is E0199 (while loading) or E0299 (while running), its text kept.
local classify = {}

-- Patterns on the message without its location, first match wins.
local SYNTAX = {
    {"^unexpected symbol", "E0101"},
    {"^'.-' expected", "E0102"},
    {"^function arguments expected", "E0102"},
    {"^unfinished string", "E0103"},
    {"^unfinished long string", "E0104"},
    {"^unfinished long comment", "E0104"},
    {"^nesting of %[%[%.%.%.%]%] is deprecated", "E0104"},
    {"^malformed number", "E0105"},
    {"^escape sequence too large", "E0106"},
    {"^invalid long string delimiter", "E0106"},
    {"^ambiguous syntax", "E0107"},
    {"^cannot use '%.%.%.' outside a vararg function", "E0108"},
    {"^no loop to break", "E0109"},
    {"local variables", "E0110"},
    {"upvalues", "E0111"},
    {"too complex", "E0112"},
    {"too long", "E0112"},
    {"too many syntax levels", "E0112"},
    {"too many lines", "E0112"},
    {"overflow", "E0112"},
}

local RUNTIME = {
    {"^attempt to call [a-z]+ '.-' %(a nil value%)", function(text)
        return text:match("^attempt to call ([a-z]+)") and
            ((text:match("^attempt to call field") or text:match("^attempt to call method")) and "E0204" or "E0201")
    end},
    {"^attempt to call a nil value", "E0201"},
    {"^attempt to call", "E0202"},
    {"^attempt to index .-%(?a nil value%)?", "E0203"},
    {"^attempt to index", "E0222"},
    {"^attempt to perform arithmetic on .-a nil value", "E0205"},
    {"^attempt to perform arithmetic", "E0206"},
    {"^attempt to concatenate", "E0207"},
    {"^attempt to compare number with userdata", "E0221"},
    {"^attempt to compare userdata with number", "E0221"},
    {"^attempt to compare", "E0208"},
    {"^table index is ", "E0209"},
    {"^bad argument #", "E0210"},
    {"^calling '.-' on bad self", "E0210"},
    {"^stack overflow", "E0211"},
    {"^C stack overflow", "E0211"},
    {"^attempt to yield across", "E0212"},
    {"^assertion failed!", "E0213"},
    {"^malformed pattern", "E0214"},
    {"^unbalanced pattern", "E0214"},
    {"^invalid capture index", "E0214"},
    {"^invalid pattern capture", "E0214"},
    {"^unfinished capture", "E0214"},
    {"^too many captures", "E0214"},
    {"^missing '%[' after", "E0214"},
    {"^invalid option '%%.-' to 'format'", "E0215"},
    {"^invalid format", "E0215"},
    {"^attempt to use a closed file", "E0216"},
    {"^file is already closed", "E0216"},
    {"^not enough memory", "E0217"},
    {"^memory allocation error", "E0217"},
    {"^cannot resume dead coroutine", "E0218"},
    {"^'for' [a-z ]+ must be a number", "E0219"},
    {"cannot wait inside a for iterator", "E0220"},
}

local function match(rules, text, default)
    for _, rule in ipairs(rules) do
        if text:find(rule[1]) then
            local code = type(rule[2]) == "function" and rule[2](text) or rule[2]
            if code then return code end
        end
    end
    return default
end

---What an error is: `{code, file?, line?, text, traceback?}`; `text` is
---the message without its location, `traceback` what follows "stack
---traceback:". nil for an error luna has no code for (a script that
---cannot be opened: its own message says it all).
---@param message string the error with its traceback, as the runtime has it
---@param while_loading boolean a syntax error (the chunk did not load)
---@return table?
function classify.error(message, while_loading)
    local head, traceback = message:match("^(.-)\nstack traceback:\n(.*)$")
    head = head or message
    -- A module that does not load (require's "error loading module"): its
    -- own syntax error, at its own place.
    local inner = head:match("^error loading module '[^\n]-' from file '[^\n]-':\n%s*(.*)$")
    if inner then
        local f, l, why = inner:match("^([^\n]-):(%d+): (.*)$")
        if f then
            return {code = match(SYNTAX, why, "E0199"), file = f, line = tonumber(l), text = why,
                traceback = traceback}
        end
    end
    local file, line, text = head:match("^([^\n]-):(%d+): (.*)$")
    if not file then
        file, line, text = nil, nil, head
        -- An error raised again without its place (error(msg, 0), a task's
        -- error at its wait): the traceback's first frame in the program's
        -- own files (not @std's "std/…" nor luna's internal chunks).
        for frame in (traceback or ""):gmatch("[^\n]+") do
            local f, l = frame:match("^%s*([^%[][^:]*%.lua):(%d+): in ")
            if f and not f:match("^std/") then
                file, line = f, tonumber(l)
                break
            end
        end
    end
    if while_loading then
        if not file then return nil end
        return {code = match(SYNTAX, text, "E0199"), file = file, line = tonumber(line), text = text,
            traceback = traceback}
    end
    return {code = match(RUNTIME, text, "E0299"), file = file, line = tonumber(line), text = text,
        traceback = traceback}
end

return classify
