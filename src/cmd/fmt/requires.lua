-- luna fmt's sort_requires (docs/specs/luna-fmt.md): a file's leading block
-- of `local x = require("module")` lines sorted by module, as StyLua's
-- --sort-requires did in the prototype. The block is the first run of such
-- lines after the file's opening comments and blank lines; a line of any
-- other kind ends it (a bare `require("x")` too: it is there for what
-- loading it does). A line keeps its trailing comment.

-- `local name = require("module")`, after formatting (parentheses and
-- double quotes; single quotes when the name holds a double quote), and an
-- optional comment: the module, or nil.
local function module_of(line)
    return line:match('^local [%a_][%w_]* = require%("([^"]*)"%)%s*%-?%-?.*$')
        or line:match("^local [%a_][%w_]* = require%('([^']*)'%)%s*%-?%-?.*$")
end

---`text` with its leading requires sorted (the same text when there is
---nothing to sort).
---@param text string
---@return string
return function(text)
    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    if text:sub(-1) == "\n" then lines[#lines] = nil end
    local first = 1
    while lines[first] and (lines[first] == "" or lines[first]:match("^#!") or lines[first]:match("^%-%-")) do
        first = first + 1
    end
    local block = {}
    local i = first
    while lines[i] and module_of(lines[i]) do
        block[#block + 1] = {module = module_of(lines[i]), line = lines[i], order = #block + 1}
        i = i + 1
    end
    if #block < 2 then return text end
    table.sort(block, function(a, b)
        if a.module ~= b.module then return a.module < b.module end
        return a.order < b.order
    end)
    for j, entry in ipairs(block) do lines[first + j - 1] = entry.line end
    return table.concat(lines, "\n") .. (text:sub(-1) == "\n" and "\n" or "")
end
