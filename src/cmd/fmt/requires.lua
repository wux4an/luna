-- luna fmt's sort_requires (internals/specs/luna-fmt.md): a file's leading block
-- of `local x = require("module")` lines sorted by module, as StyLua's
-- --sort-requires did in the prototype. Only lines that are exactly that
-- (a name, a literal without escapes, at most a line comment after it)
-- form the block, and their names must differ: such a line refers to no
-- other, so sorting only changes the order modules load in. The block is
-- the first run of them after the opening blank lines, shebang and line
-- comments; a line of any other kind ends it (a bare `require("x")` too:
-- it is there for what loading it does). A long comment (`--[[`) before
-- it, or a name declared twice in it, leaves the file as it is.

-- The name and module of a line that is exactly a require, or nil.
local function require_of(line)
  local name, quote, module, rest = line:match("^local ([%a_][%w_]*) = require%(([\"'])([^\"'\\]*)%2%)(.*)$")
  if not name or quote == nil then return nil end
  if rest ~= "" and not rest:match("^%s+%-%-") then return nil end
  if rest:match("^%s+%-%-%[=*%[") then return nil end
  return name, module
end

---`text` with its leading requires sorted (the same text when there is
---nothing to sort, or when it cannot be done safely).
---@param text string
---@return string
return function(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  if text:sub(-1) == "\n" then lines[#lines] = nil end
  local first = 1
  if lines[1] and lines[1]:match("^#") then first = 2 end
  while lines[first] and (lines[first]:match("^%s*$") or lines[first]:match("^%s*%-%-")) do
    if lines[first]:match("^%s*%-%-%[=*%[") then return text end
    first = first + 1
  end
  local block, names = {}, {}
  local i = first
  while lines[i] do
    local name, module = require_of(lines[i])
    if not name then break end
    if names[name] then return text end
    names[name] = true
    block[#block + 1] = { module = module, line = lines[i], order = #block + 1 }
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
