-- What a doctest program (luna.cmd.doc.doctest) calls: its tests, and the
-- check of each `-->`. `expr --> value` compares with a Lua literal (deep
-- equality, as test.eq), `--> ...` only runs, `--> error: text` expects
-- an error with `text` in its message (`text...`: how it starts). A value
-- that is not a literal (`--> table: 0x…`, prose) or that has an ellipsis
-- (`--> "01ARZ3…"`, shown in part) is not checked; `print(x) --> text`
-- compares what print writes. With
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

---The check of `print(x) --> text`: what print writes for `x` is the
---text after the arrow (a string's without its quotes).
---@param pos string
---@param fn fun(): ...
---@param expected string
function check.printed(pos, fn, expected)
  local values = pack(fn())
  local parts = {}
  for i = 1, values.n do parts[i] = tostring(values[i]) end
  -- print's tabs as the docs write them: spaces.
  local got = (table.concat(parts, "\t"):gsub("%s+", " "))
  expected = expected:gsub("%s+", " ")
  if got == expected or expected:find("\226\128\166", 1, true) then return end
  -- A quoted string or a number after the arrow: its value, as printed.
  local chunk = loadstring("return " .. expected)
  if chunk then
    setfenv(chunk, {})
    local ok, literal = pcall(chunk)
    if ok and (type(literal) == "string" and got == literal or type(literal) == "number" and tonumber(got) == literal) then
      return
    end
  end
  -- What print wrote is the value --fix writes (text, never quoted).
  local path = os.getenv("LUNA_DOC_FIX")
  if path then
    local f = io.open(path, "a")
    if f then
      f:write(pos, "\t", got, "\n")
      f:close()
    end
    return
  end
  error(("%s: %s"):format(pos, t("printed {got}, expected {expected}", { got = got, expected = expected })), 0)
end

-- An int64 against the number written after the arrow: by its digits
-- (Lua 5.1 never compares a userdata with a number).
local function int64_matches(got, expected, want)
  local int64 = package.loaded["@std.int64"]
  if not (int64 and int64.is(got)) then return nil end
  return tostring(got) == expected or (type(want) == "number" and tostring(got) == ("%.0f"):format(want))
    or (int64.is(want) and tostring(got) == tostring(want))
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
  -- An ellipsis (…) says the value is only shown in part: not checked.
  if expected:find("\226\128\166", 1, true) then return unpack(got, 1, got.n) end
  local chunk = loadstring("return " .. expected)
  if not chunk then return unpack(got, 1, got.n) end
  -- A literal: nothing of the program's is visible from it.
  -- A name it reads is no literal: reading it raises, and nothing is checked.
  setfenv(chunk, setmetatable({ math = { huge = math.huge, pi = math.pi } }, { __index = function() error("") end }))
  local ok, want = pcall(function() return pack(chunk()) end)
  if not ok then return unpack(got, 1, got.n) end
  local same, err
  local as_int64
  if want.n <= 1 then as_int64 = int64_matches(got[1], expected, want[1]) end
  if as_int64 ~= nil then
    same, err = as_int64,
      t("the value is {got}, and the example expects {expected}", { expected = expected, got = tostring(got[1]) })
  elseif want.n <= 1 then
    same, err = pcall(test.eq, got[1], want[1])
  else
    local first = { n = want.n }
    for i = 1, want.n do first[i] = got[i] end
    same, err = pcall(test.eq, first, want)
  end
  if not same then
    record(pos, want.n <= 1 and { n = 1, got[1] } or pack(unpack(got, 1, want.n)))
    -- luna doc --fix: every value of the block is recorded, so one run
    -- fixes them all.
    if not os.getenv("LUNA_DOC_FIX") then error(pos .. ": " .. message_of(err), 0) end
  end
  return unpack(got, 1, got.n)
end

return check
