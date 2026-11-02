-- What a doctest program (luna.cmd.doc.doctest) calls: its tests, and the
-- check of each `-->`. `expr --> value` compares with a Lua literal (deep
-- equality, as test.eq), `--> ...` only runs, `--> error: text` expects
-- an error with `text` in its message (`text...`: how it starts). A value
-- that is not a literal (`--> table: 0x…`, prose) is not checked. With
-- LUNA_DOC_FIX set to a file, each value that differs is written there
-- (`pos\tliteral\n`) for `luna doc --fix`.
local test = require("@std.test")
local t = require("luna.cmd.lib.i18n")

local check = {}

local function pack(...)
  return { n = select("#", ...), ... }
end

-- An error's message without the position Lua puts in front of it.
local function message_of(err)
  return (tostring(err):gsub("^[^\n:]*:%d+: ", ""))
end

-- The literal of `values`, as `--fix` writes it (nil when one has none).
local function literal(values)
  local serialize = require("@std.serialize")
  local parts = {}
  for i = 1, math.max(values.n, 1) do
    local ok, text = pcall(serialize.dump, values[i])
    if not ok then return nil end
    parts[i] = text:gsub("^return ", "")
  end
  return table.concat(parts, ", ")
end

local function record(pos, got)
  local path = os.getenv("LUNA_DOC_FIX")
  if not path then return end
  local text = literal(got)
  if not text then return end
  local f = io.open(path, "a")
  if f then
    f:write(pos, "\t", text, "\n")
    f:close()
  end
end

---A test of a doctest program: @std.test's.
---@param name string
---@param fn function
function check.test(name, fn)
  test(name, fn)
end

---A `should-raise` block: `fn` must raise.
---@param pos string
---@param fn function
function check.raises(pos, fn)
  if pcall(fn) then error(pos .. ": " .. t("the example should have raised an error, and it did not"), 0) end
end

---The check of one `-->`: `fn` gives the values, `expected` is the text
---after the arrow. Returns `fn`'s values (`local x = f() --> 1` keeps x).
---@param pos string
---@param fn fun(): ...
---@param expected string
---@return ...
function check.check(pos, fn, expected)
  if expected == "..." then return fn() end
  local wanted_error = expected:match("^error:%s*(.-)%s*$")
  if wanted_error then
    local ok, err = pcall(fn)
    if ok then error(pos .. ": " .. t("expected an error ({text}), but there was none", { text = wanted_error }), 0) end
    local got = message_of(err)
    local start = wanted_error:match("^(.-)%.%.%.$")
    local matches
    if start then
      matches = got:sub(1, #start) == start
    else
      matches = got:find(wanted_error, 1, true) ~= nil
    end
    if not matches then
      error(pos .. ": " .. t("expected an error with {text}, got {got}",
        { text = ("%q"):format(wanted_error), got = ("%q"):format(got) }), 0)
    end
    return
  end
  local got = pack(fn())
  local chunk = loadstring("return " .. expected)
  if not chunk then return unpack(got, 1, got.n) end
  -- A literal: nothing of the program's is visible from it.
  -- A name it reads is no literal: reading it raises, and nothing is checked.
  setfenv(chunk, setmetatable({ math = { huge = math.huge, pi = math.pi } }, { __index = function() error("") end }))
  local ok, want = pcall(function() return pack(chunk()) end)
  if not ok then return unpack(got, 1, got.n) end
  local same, err
  if want.n <= 1 then
    same, err = pcall(test.eq, got[1], want[1])
  else
    local first = { n = want.n }
    for i = 1, want.n do first[i] = got[i] end
    same, err = pcall(test.eq, first, want)
  end
  if not same then
    record(pos, want.n <= 1 and { n = 1, got[1] } or pack(unpack(got, 1, want.n)))
    error(pos .. ": " .. message_of(err), 0)
  end
  return unpack(got, 1, got.n)
end

return check
