-- Reads and writes TOML 1.1 documents.
--
-- [`decode`] turns a document into a Lua table. Integers become numbers, or
-- `@std.int64` values beyond ±2^53; dates and times stay strings, as RFC 3339
-- writes them. [`encode`] writes a table back as TOML, with its keys sorted.
-- An empty array and an empty table differ: decoded arrays carry the
-- [`toml.array`] metatable, and [`toml.array`] marks a table as an array.
--
-- # Examples
--
-- ```lua
-- local config = assert(toml.decode('[package]\nname = "hello"\n'))
-- config.package.name --> "hello"
-- toml.encode({ port = 8080 }) --> "port = 8080\n"
-- ```

-- (Developer notes: decoding is the native core in src/std/toml/native.c
-- (@std.toml.native, tomlc17); encoding, dates and the array mark are Lua.
-- internals/specs/std-toml.md and std-toml-encode.md.)

local int64 = require("@std.int64")
local core = require("@std.toml.native")

---@class std.toml
local toml = {}

--- The metatable of decoded arrays. Calling it marks a table as an array for
--- [`toml.encode`]; calling it without a table makes an empty array.
---
--- # Examples
---
--- ```lua
--- toml.encode({ tags = toml.array() }) --> 'tags = []\n'
--- ```
---@class std.toml.array_marker
---@overload fun(t?: table): table

--- The metatable of every decoded array, so an empty array (`[]`) can be told
--- apart from an empty table (`{}`).
---
--- # Examples
---
--- ```lua
--- local v = toml.decode("a = []")
--- getmetatable(v.a) == toml.array --> true
--- ```
---@type std.toml.array_marker
toml.array = core.array
setmetatable(toml.array, {
  __call = function(_, t)
    if t == nil then t = {} end
    if type(t) ~= "table" then
      error(("bad argument #1 to 'array' (table expected, got %s)"):format(type(t)), 2)
    end
    local mt = getmetatable(t)
    if mt ~= nil and mt ~= toml.array then error("toml.array: the table already has a metatable", 2) end
    return setmetatable(t, toml.array)
  end,
})

--- Decodes a TOML document into a Lua table.
---
--- Tables and inline tables become tables, and arrays become tables marked
--- with [`toml.array`]. Dates and times stay RFC 3339 strings. An invalid
--- document returns `nil`, a message with its line, and the code `invalid`.
---
--- # Examples
---
--- ```lua
--- local config, err = toml.decode('[package]\nname = "hello"\n')
--- if not config then error(err) end
--- config.package.name --> "hello"
--- ```
---
--- Dates stay strings, as written:
---
--- ```lua
--- toml.decode("released = 2026-10-04").released --> "2026-10-04"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the document is not valid TOML; the message starts with
---   `toml.decode: line N:`.
---
--- ```lua
--- local value, message, code = toml.decode("a = ")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- ```lua should-raise
--- toml.decode(nil)
--- ```
---@param text string the TOML document
---@return table? value the decoded document
---@return string? err why the document is invalid, with its line
---@return string? code a stable code (see Errors)
function toml.decode(text)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'decode' (string expected, got %s)"):format(type(text)), 2)
  end
  return core.decode(text)
end

-- --- dates ------------------------------------------------------------------

local Date = { __tostring = function(self) return self.text end }

local DAYS = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function valid_date(y, m, d)
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if m < 1 or m > 12 or d < 1 or d > DAYS[m] then return false end
  if m == 2 and d == 29 then return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) end
  return true
end

local function valid_time(h, mi, s)
  return tonumber(h) <= 23 and tonumber(mi) <= 59 and tonumber(s) <= 60
end

--- Makes a date or time for [`toml.encode`] from its RFC 3339 text: an offset
--- date-time, a local date-time, a local date or a local time. The `T` may be
--- a space.
---
--- # Examples
---
--- ```lua
--- toml.encode({ released = toml.date("2026-10-04") }) --> 'released = 2026-10-04\n'
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `text` is not a valid date or time.
---
--- ```lua
--- local date, message, code = toml.date("2026-13-01")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- ```lua should-raise
--- toml.date(20261001)
--- ```
---@param text string the date or time, as RFC 3339 writes it
---@return std.toml.date? date the date or time, or `nil`
---@return string? err why `text` is not a date or time
---@return string? code a stable code (see Errors)
function toml.date(text)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'date' (string expected, got %s)"):format(type(text)), 2)
  end
  local ok
  local y, m, d, rest = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
  if y then
    ok = valid_date(y, m, d)
    if ok and rest ~= "" then
      local h, mi, s, frac, zone = rest:match("^[Tt ](%d%d):(%d%d):(%d%d)(%.?%d*)(.*)$")
      ok = h and (frac == "" or #frac > 1) and valid_time(h, mi, s)
      if ok and zone ~= "" then
        local zh, zm = zone:match("^[+-](%d%d):(%d%d)$")
        ok = zone == "Z" or zone == "z" or (zh and tonumber(zh) <= 23 and tonumber(zm) <= 59)
      end
    end
  else
    local h, mi, s, frac = text:match("^(%d%d):(%d%d):(%d%d)(%.?%d*)$")
    ok = h and (frac == "" or #frac > 1) and valid_time(h, mi, s)
  end
  if not ok then return nil, ("toml.date: invalid date or time %q"):format(text), "invalid" end
  return (setmetatable({ text = text }, Date)) --[[@as std.toml.date]]
end

--- A date or time made by [`toml.date`]. [`toml.encode`] writes its text as
--- it is.
---
--- # Examples
---
--- ```lua
--- local when = toml.date("1979-05-27T07:32:00Z")
--- tostring(when) --> "1979-05-27T07:32:00Z"
--- when.text --> "1979-05-27T07:32:00Z"
--- ```
---@class std.toml.date
---@field text string the date or time, as written

-- --- encode -----------------------------------------------------------------

local function fail(path, what)
  error(("toml.encode: %s at %s"):format(what, path == "" and "the top" or path), 0)
end

local function is_identifier(key)
  return key:match("^[%w_%-]+$") ~= nil
end

local ESCAPES = {
  ['"'] = '\\"',
  ["\\"] = "\\\\",
  ["\b"] = "\\b",
  ["\t"] = "\\t",
  ["\n"] = "\\n",
  ["\f"] = "\\f",
  ["\r"] = "\\r",
}

local function valid_utf8(s)
  local i, n = 1, #s
  while i <= n do
    local c = s:byte(i)
    local extra, min
    if c < 0x80 then
      extra = 0
    elseif c >= 0xC2 and c <= 0xDF then
      extra, min = 1, 0x80
    elseif c >= 0xE0 and c <= 0xEF then
      extra, min = 2, 0x800
    elseif c >= 0xF0 and c <= 0xF4 then
      extra, min = 3, 0x10000
    else
      return false
    end
    if extra > 0 then
      local code = c % (2 ^ (6 - extra))
      for k = 1, extra do
        local b = s:byte(i + k)
        if not b or b < 0x80 or b > 0xBF then return false end
        code = code * 64 + b % 64
      end
      if code < min or code > 0x10FFFF or (code >= 0xD800 and code <= 0xDFFF) then return false end
    end
    i = i + extra + 1
  end
  return true
end

local function quote(s, path)
  if not valid_utf8(s) then fail(path, "a string that is not UTF-8") end
  return '"' .. s:gsub('[%c"\\]', function(c)
    return ESCAPES[c] or ("\\u%04X"):format(c:byte())
  end) .. '"'
end

-- A string with line breaks as a multi-line basic string ("""…"""):
-- quotes and backslashes escaped, line breaks kept.
local function multiline(s, path)
  if not valid_utf8(s) then fail(path, "a string that is not UTF-8") end
  return '"""\n' .. s:gsub('[%c"\\]', function(c)
    if c == "\n" then return "\n" end
    return ESCAPES[c] or ("\\u%04X"):format(c:byte())
  end) .. '"""'
end

local function key_text(key, path)
  if type(key) ~= "string" then fail(path, ("a %s key (TOML keys are strings)"):format(type(key))) end
  return is_identifier(key) and key or quote(key, path)
end

local function join(path, key)
  if type(key) == "number" then return ("%s[%d]"):format(path, key) end
  return path == "" and key or path .. "." .. key
end

-- What a table is: "array" (marked, or keys exactly 1..n, n > 0) or
-- "table"; raises for mixed keys and holes.
local function shape(t, path)
  if getmetatable(t) == toml.array then
    local n = #t
    for k in pairs(t) do
      if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then
        fail(path, "an array with keys other than 1..n")
      end
    end
    return "array"
  end
  local count, max, strings = 0, 0, false
  for k in pairs(t) do
    count = count + 1
    if type(k) == "number" and k >= 1 and k == math.floor(k) then
      if k > max then max = k end
    else
      strings = true
    end
  end
  if count == 0 or (strings and max == 0) then return "table" end
  if strings then fail(path, "a table with both list items and other keys") end
  if max ~= count then fail(path, "a list with a nil hole") end
  return "array"
end

local function is_table_list(t, path)
  if #t == 0 then return false end
  for i = 1, #t do
    local v = t[i]
    if type(v) ~= "table" or getmetatable(v) == Date or shape(v, join(path, i)) ~= "table" then
      return false
    end
  end
  return true
end

local function number_text(x)
  if x ~= x then return "nan" end
  if x == math.huge then return "inf" end
  if x == -math.huge then return "-inf" end
  if x == math.floor(x) and math.abs(x) <= 2 ^ 53 then return ("%.0f"):format(x) end
  local text
  for precision = 15, 17 do
    text = ("%." .. precision .. "g"):format(x)
    if tonumber(text) == x then break end
  end
  if not text:find("[%.eEn]") then text = text .. ".0" end -- a float, not an integer
  return text
end

local value_text

-- An inline table: {a = 1, b = "x"}.
local function inline_table(t, path, seen)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  for _, k in ipairs(keys) do key_text(k, join(path, tostring(k))) end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    parts[#parts + 1] = key_text(k, path) .. " = " .. value_text(t[k], join(path, k), seen)
  end
  return #parts == 0 and "{}" or "{ " .. table.concat(parts, ", ") .. " }"
end

-- A value written inline (after `key = ` or inside an inline array).
function value_text(v, path, seen)
  local kind = type(v)
  if kind == "string" then
    return v:find("\n", 1, true) and multiline(v, path) or quote(v, path)
  elseif kind == "number" then
    return number_text(v)
  elseif kind == "boolean" then
    return tostring(v)
  elseif kind == "userdata" then
    if int64.is(v) then
      if v:is_unsigned() and v:signed():lt(0) then
        fail(path, "an integer beyond TOML's 64-bit range")
      end
      return tostring(v)
    end
    fail(path, "a userdata")
  elseif kind == "table" then
    if getmetatable(v) == Date then return v.text end
    if seen[v] then fail(path, "a table that contains itself (a cycle)") end
    seen[v] = true
    local text
    if shape(v, path) == "array" then
      local parts = {}
      for i = 1, #v do parts[i] = value_text(v[i], join(path, i), seen) end
      text = "[" .. table.concat(parts, ", ") .. "]"
    else
      text = inline_table(v, path, seen)
    end
    seen[v] = nil
    return text
  end
  fail(path, "a " .. kind .. " (TOML cannot hold it)")
end

--- The options of [`encode`].
---@class std.toml.encode_options
---@field indent? string written before each nested section's keys; default `""`

--- Writes a table as TOML text.
---
--- Keys are sorted. Plain values come first, then tables as `[a.b]`
--- sections, then lists of tables as `[[a]]`. Keys are bare when they can be;
--- an empty table is a table unless it is marked with [`toml.array`].
---
--- # Examples
---
--- ```lua
--- toml.encode({ package = { name = "app", version = "0.1.0" } })
--- --> '[package]\nname = "app"\nversion = "0.1.0"\n'
--- ```
---
--- With `indent`, nested sections are indented:
---
--- ```lua
--- toml.encode({ a = { b = { c = 1 } } }, { indent = "  " }) --> "[a]\n\n  [a.b]\n  c = 1\n"
--- ```
---
--- # Raises
---
--- Raises, naming the key, for a value TOML cannot hold: a function, a cycle,
--- a mixed or holed list, or a key that is not a string.
---
--- ```lua should-raise
--- toml.encode({ f = print })
--- ```
---@param t table the table to write
---@param opts? std.toml.encode_options
---@return string
function toml.encode(t, opts)
  if type(t) ~= "table" or getmetatable(t) == Date then
    error(("bad argument #1 to 'encode' (table expected, got %s)"):format(type(t)), 2)
  end
  if opts ~= nil and type(opts) ~= "table" then
    error(("bad argument #2 to 'encode' (table expected, got %s)"):format(type(opts)), 2)
  end
  local indent = opts and opts.indent or ""
  if type(indent) ~= "string" then error("toml.encode: opts.indent must be a string", 2) end
  local ok, result = pcall(function()
    if shape(t, "") ~= "table" then fail("", "an array (the document is a table)") end
    local out = {}
    local seen = {}
    -- Writes the body of the table `node` at `path` (a list of keys),
    -- then its sections.
    local function section(node, keys, header)
      if seen[node] then fail(table.concat(keys, "."), "a table that contains itself (a cycle)") end
      seen[node] = true
      local path = table.concat(keys, ".")
      local pad = indent:rep(math.max(#keys - 1, 0))
      local names = {}
      for k in pairs(node) do names[#names + 1] = k end
      for _, k in ipairs(names) do key_text(k, path) end
      table.sort(names)
      local plain, tables, lists = {}, {}, {}
      for _, k in ipairs(names) do
        local v = node[k]
        local child = join(path, k)
        if type(v) == "table" and getmetatable(v) ~= Date then
          local s = shape(v, child)
          if s == "table" then
            tables[#tables + 1] = k
          elseif is_table_list(v, child) then
            lists[#lists + 1] = k
          else
            plain[#plain + 1] = k
          end
        else
          plain[#plain + 1] = k
        end
      end
      if header then
        if #out > 0 then out[#out + 1] = "" end
        out[#out + 1] = pad .. header
      end
      for _, k in ipairs(plain) do
        out[#out + 1] = pad .. key_text(k, path) .. " = " .. value_text(node[k], join(path, k), seen)
      end
      for _, k in ipairs(tables) do
        local child = { unpack(keys) }
        child[#child + 1] = key_text(k, path)
        section(node[k], child, "[" .. table.concat(child, ".") .. "]")
      end
      for _, k in ipairs(lists) do
        local child = { unpack(keys) }
        child[#child + 1] = key_text(k, path)
        for _, item in ipairs(node[k]) do
          section(item, child, "[[" .. table.concat(child, ".") .. "]]")
        end
      end
      seen[node] = nil
    end
    section(t, {}, nil)
    return #out == 0 and "" or table.concat(out, "\n") .. "\n"
  end)
  if not ok then error(result, 2) end
  return result
end

return toml
