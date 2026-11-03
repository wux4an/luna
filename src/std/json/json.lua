-- Encodes and decodes JSON, and JSON Lines, without losing what JSON can
-- carry: `null`, empty arrays and exact integers.
--
-- [`encode`] writes a Lua value as JSON text and [`decode`] reads it back.
-- JSON has `null` and arrays, which Lua tables cannot hold as they are, so
-- they come as [`null`] and as tables marked with [`array`]. Integers beyond
-- ±2^53 decode as `@std.int64` values, so no digit is rounded away.
--
-- # Examples
--
-- ```lua
-- json.encode({ tags = json.array() }) --> '{"tags":[]}'
-- local value = assert(json.decode('{"a":[1,null]}'))
-- value.a[2] == json.null --> true
-- ```

-- (Developer notes: the native core is src/std/json/native.c (@std.json.native):
-- luna's decoder, and cJSON's encoder. JSON Lines are in this file.
-- internals/specs/std-json.md and std-json-plus.md.)

local core = require("@std.json.native")
require("@std.int64") -- integers beyond 2^53 decode as int64 values

---@class std.json
local json = {}

--- The sentinel for JSON's `null`. [`decode`] returns it for each `null`, and
--- [`encode`] writes it as `null`. A `nil` could not keep the place of a `null`
--- in an array or an object.
---
--- # Examples
---
--- ```lua
--- local value = json.decode("[1,null]")
--- value[2] == json.null --> true
--- ```
---@type userdata
json.null = core.null

--- Marks a table as a JSON array, and returns it. Without an argument, makes an
--- empty array.
---
--- # Examples
---
--- ```lua
--- json.encode(json.array()) --> "[]"
--- json.encode(json.array({ 1, 2 })) --> "[1,2]"
--- ```
---
--- # Raises
---
--- Raises if `t` already has a metatable.
---
--- ```lua should-raise
--- json.array(setmetatable({}, {}))
--- ```
---@generic T: table
---@param t? T the table to mark; an empty table when omitted
---@return T array the marked table
function json.array(t)
  return core.array(t)
end

--- The options of [`encode`].
---@class std.json.encode_options
---@field pretty? boolean indents the output with tabs; default `false`

--- Encodes a Lua value as JSON text.
---
--- A table is an array if it is marked with [`array`] or if its keys are exactly
--- 1 to n. Otherwise it is an object, and its numeric keys are written as
--- strings. An empty table that is not marked is `{}`. An `@std.int64` value is
--- written exactly.
---
--- # Examples
---
--- ```lua
--- json.encode({ name = "luna", tags = json.array() }) --> '{"name":"luna","tags":[]}'
--- json.encode({ a = { 1 } }, { pretty = true }) --> '{\n\t"a":\t[1]\n}'
--- ```
---
--- # Raises
---
--- Raises, with the path of the value, for a cycle, a NaN or an infinity, a
--- function, a userdata, or a key that is neither a string nor a number.
---
--- ```lua should-raise
--- json.encode({ f = print })
--- ```
---@param value any the value to encode
---@param opts? std.json.encode_options
---@return string text the JSON text
function json.encode(value, opts)
  return core.encode(value, opts)
end

local function check_opts(opts, n, func)
  if opts == nil then return {} end
  if type(opts) ~= "table" then
    error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(opts)), 3)
  end
  return opts
end

--- The options of [`decode`] and [`lines`].
---@class std.json.decode_options
---@field comments? boolean accepts JSONC comments and trailing commas; default `false`
---@field int64? boolean exact integers beyond 2^53 as `@std.int64` values; `false` rounds them to numbers; default `true`

--- Decodes a JSON text into Lua values.
---
--- `null` becomes [`null`], and arrays come back marked with [`array`], so
--- `encode` of the result loses neither `[]` nor `null`. Integers are exact:
--- beyond ±2^53 they are `@std.int64` values. `opts.int64 = false` rounds them
--- to numbers instead. `opts.comments` accepts JSONC: `//` and `/* */`
--- comments, and trailing commas.
---
--- # Examples
---
--- ```lua
--- json.decode('{"a": [1, 2]}').a[2] --> 2
--- json.decode('{"a": 1 // one\n}', { comments = true }).a --> 1
--- json.decode("9007199254740993") --> 9007199254740993
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
---- `invalid`: the text is not valid JSON. The message names the line and the
---  column, such as `json.decode: line 1, column 4`.
---
--- ```lua
--- local value, message, code = json.decode("[1,]")
--- code --> "invalid"
--- message --> "json.decode: line 1, column 4: unexpected character ']'"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, or `opts` is not a table.
---
--- ```lua should-raise
--- json.decode(nil)
--- ```
---@param text string the JSON text
---@param opts? std.json.decode_options
---@return any? value the decoded value
---@return string? err why the text is not valid JSON, with its line and column
---@return string? code a stable code (see Errors)
function json.decode(text, opts)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'decode' (string expected, got %s)"):format(type(text)), 2)
  end
  opts = check_opts(opts, 2, "decode")
  return core.decode(text, opts.comments, opts.int64 ~= false)
end

-- The lines of a source: a string, a function that returns lines (like
-- fs.lines), an object with read_line (a file of @std.fs) or with
-- read("*l") (a file of io).
local function line_reader(source)
  if type(source) == "string" then
    local pos = 1
    return function()
      if pos > #source then return nil end
      local line_end = source:find("\n", pos, true)
      local line = source:sub(pos, (line_end or #source + 1) - 1)
      pos = (line_end or #source) + 1
      return line
    end
  end
  if type(source) == "function" then return source end
  local ok, read_line = pcall(function() return source.read_line end)
  if ok and type(read_line) == "function" then
    return function()
      local line, err = source:read_line()
      if line == nil and err then error("json.lines: " .. err, 2) end
      return line
    end
  end
  local read
  ok, read = pcall(function() return source.read end)
  if ok and type(read) == "function" then
    return function() return source:read("*l") end
  end
  error(("bad argument #1 to 'lines' (string, line iterator or readable expected, got %s)"):format(type(source)), 3)
end

--- Returns an iterator over the values of JSON Lines: one value per line. Blank
--- lines are skipped.
---
--- `source` is a string, a function that returns lines (such as
--- `fs.lines(path)`), an open file of `@std.fs` (its `read_line`), or any object
--- with `read("*l")`. A line that does not decode is returned as `false`, a
--- message and `"invalid"`, and the iteration goes on. A `nil` would end the
--- loop instead, so check the second value: `false` is a JSON value too.
---
--- # Examples
---
--- ```lua
--- local total = 0
--- for record in json.lines('{"n":1}\n\n{"n":2}\n') do total = total + record.n end
--- total --> 3
--- ```
---
--- A line that does not decode:
---
--- ```lua
--- local ok, message, code = json.lines("nope")()
--- ok --> false
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `source` is not a string, a function or a readable object.
---
--- ```lua should-raise
--- json.lines(42)
--- ```
---@param source string|(fun(): string?)|std.fs.file|{read: fun(self, format: string): string?} the text, the lines or the file to read
---@param opts? std.json.decode_options the options of [`decode`]
---@return fun(): any, string?, string? iterator the next value, or `false`, a message and a code
function json.lines(source, opts)
  local next_line = line_reader(source)
  opts = check_opts(opts, 2, "lines")
  local number = 0
  return function()
    while true do
      local line = next_line()
      if line == nil then return nil end
      number = number + 1
      line = line:gsub("\r$", "")
      if line:find("%S") then
        local value, err = core.decode(line, opts.comments, opts.int64 ~= false)
        if value == nil then
          return false, ("json.lines: line %d, %s"):format(number, (err:gsub("^json%.decode: line 1, ", ""))),
            "invalid"
        end
        return value
      end
    end
  end
end

--- Encodes each value of `list` as compact JSON on its own line, each followed
--- by a newline. The result is JSON Lines.
---
--- # Examples
---
--- ```lua
--- json.encode_lines({ { a = 1 }, { a = 2 } }) --> '{"a":1}\n{"a":2}\n'
--- ```
---
--- # Raises
---
--- Raises if `list` is not a table.
---
--- ```lua should-raise
--- json.encode_lines("x")
--- ```
---@param list any[] the values to encode, one per line
---@return string text the JSON Lines text
function json.encode_lines(list)
  if type(list) ~= "table" then
    error(("bad argument #1 to 'encode_lines' (table expected, got %s)"):format(type(list)), 2)
  end
  local out = {}
  for i = 1, #list do out[i] = core.encode(list[i]) .. "\n" end
  return table.concat(out)
end

return json
