-- Reads and writes CSV, as RFC 4180 defines it and as spreadsheets send it.
-- [`decode`] reads a whole text, [`rows`] reads a file row by row in blocks of
-- 64 KiB, and [`encode`] and [`writer`] write rows. Values are strings, because
-- CSV has no types.
--
-- Malformed text is an error: the functions return `nil, message, "invalid"`,
-- and the message gives the line and the column.
--
-- # Examples
--
-- ```lua
-- local people = assert(csv.decode("name,age\nAna,30\n", { header = true }))
-- people[1].name --> "Ana"
-- local text = csv.encode({ { "name", "note" }, { "Ana", "likes, commas" } })
-- text --> 'name,note\r\nAna,"likes, commas"\r\n'
-- ```

-- Developer notes: a Lua module with one parser for `decode` and `rows`, which
-- keeps an incomplete record for the next block (internals/specs/std-csv.md).
---@class std.csv
local csv = {}

local BOM = "\239\187\191"
local CHUNK = 65536

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function options(opts, func)
  opts = opts or {}
  if type(opts) ~= "table" then error(("bad argument #2 to '%s' (table expected)"):format(func), 3) end
  local delimiter, quote = opts.delimiter or ",", opts.quote or '"'
  for _, c in ipairs({ delimiter, quote }) do
    if type(c) ~= "string" or #c ~= 1 or c == "\r" or c == "\n" then
      error(("csv.%s: delimiter and quote must be one byte (not a line break)"):format(func), 3)
    end
  end
  if delimiter == quote then error(("csv.%s: delimiter and quote must differ"):format(func), 3) end
  return {
    delimiter = delimiter,
    quote = quote,
    header = opts.header,
    strict = opts.strict,
    crlf = opts.crlf ~= false,
    bom = opts.bom,
  }
end

-- Line breaks in s: "\r\n", "\n" or a lone "\r" each count once.
local function count_lines(s)
  local _, crlf = s:gsub("\r\n", "")
  local _, lf = s:gsub("\n", "")
  local _, cr = s:gsub("\r", "")
  return lf + cr - crlf
end

-- A parser: feed(text, final) returns the complete rows (lists of
-- strings), and an error message when a record is malformed (the rows
-- before it are returned too).
local function parser(o)
  local buffer, line_base, started = "", 1, false
  local special = "[" .. ("%" .. o.delimiter) .. ("%" .. o.quote) .. "\r\n]"

  local function position(at)
    local before = buffer:sub(1, at - 1)
    local line = line_base + count_lines(before)
    local last = before:match(".*()[\r\n]") or 0
    return ("line %d, column %d"):format(line, at - last)
  end

  -- One record at i: fields, next index; nil when more input is needed;
  -- false, message on an error.
  local function record(i, final)
    local fields, pos, n = {}, i, #buffer
    local empty_line = buffer:sub(i, i) == "\n" or buffer:sub(i, i) == "\r"
    while true do
      local c = buffer:sub(pos, pos)
      local field, stop
      if c == o.quote then
        local parts, j = {}, pos + 1
        while true do
          local k = buffer:find(o.quote, j, true)
          if not k then
            if final then return false, position(pos) .. ": unterminated quoted field" end
            return nil
          end
          parts[#parts + 1] = buffer:sub(j, k - 1)
          if k == n and not final then return nil end
          if buffer:sub(k + 1, k + 1) == o.quote then
            parts[#parts + 1] = o.quote
            j = k + 2
          else
            stop = k + 1
            break
          end
        end
        field = table.concat(parts)
        local after = buffer:sub(stop, stop)
        if after ~= "" and after ~= o.delimiter and after ~= "\r" and after ~= "\n" then
          return false, position(stop) .. ": text after a closing quote"
        end
      else
        local k = buffer:find(special, pos)
        if not k then
          if not final then return nil end
          k = n + 1
        elseif buffer:sub(k, k) == o.quote then
          return false, position(k) .. ": quote in an unquoted field"
        end
        field, stop = buffer:sub(pos, k - 1), k
      end
      fields[#fields + 1] = field
      local after = buffer:sub(stop, stop)
      if after == o.delimiter then
        pos = stop + 1
      elseif after == "" then
        return fields, stop
      elseif after == "\n" then
        return (empty_line and #fields == 1 and field == "") and {} or fields, stop + 1
      else -- "\r", maybe "\r\n"
        if stop == n and not final then return nil end
        local next_ = buffer:sub(stop + 1, stop + 1) == "\n" and stop + 2 or stop + 1
        return (empty_line and #fields == 1 and field == "") and {} or fields, next_
      end
    end
  end

  return function(text, final)
    buffer = buffer .. text
    if not started and (#buffer >= 3 or final) then
      if buffer:sub(1, 3) == BOM then buffer = buffer:sub(4) end
      started = true
    end
    if not started then return {} end
    local rows, i = {}, 1
    while i <= #buffer do
      local fields, next_ = record(i, final)
      if fields == nil then break end
      if fields == false then return rows, next_ end
      if #fields > 0 then
        rows[#rows + 1] = fields
        rows[#rows].line = line_base + count_lines(buffer:sub(1, i - 1))
      end
      i = next_
    end
    line_base = line_base + count_lines(buffer:sub(1, i - 1))
    buffer = buffer:sub(i)
    return rows
  end
end

-- Turns rows into records when opts.header asks for it.
local function recorder(o)
  local names = type(o.header) == "table" and o.header or nil
  return function(row)
    local line = row.line
    row.line = nil
    if not o.header then return row end
    if not names then
      names = row
      return nil
    end
    if o.strict and #row ~= #names then
      return false, ("line %d: %d field(s), expected %d"):format(line, #row, #names)
    end
    local record = {}
    for i, value in ipairs(row) do
      record[names[i] or i] = value
    end
    return record
  end
end

---The options of [`decode`].
---@class std.csv.decode_options
---@field delimiter? string the byte between two fields (default `","`)
---@field quote? string the byte that quotes a field (default `'"'`)
---@field header? boolean|string[] the names of the fields: `true` takes them from the first row, a list gives them (default: the rows are lists)
---@field strict? boolean a row with another field count than the header is `invalid` (default `false`)

--- Reads CSV text into rows (lists of strings), or into records with `header`.
---
--- With `header = true`, the first row names the fields. A list names them
--- instead, for data with no header row. A record keeps an extra field under
--- its position (`record[3]`), and a missing field is `nil`. A UTF-8 byte order
--- mark is skipped, and empty lines are skipped.
---
--- # Examples
---
--- ```lua
--- local rows = assert(csv.decode('name,age\n"Doe, J.",42\n'))
--- rows[2][1] --> "Doe, J."
--- ```
---
--- With `header = true`, each row is a record:
---
--- ```lua
--- local people = assert(csv.decode("name,age\nann,7\n", { header = true }))
--- people[1].age --> "7"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is malformed, or with `strict` a row has another
---   field count than the header. The message gives the line and the column.
---
--- ```lua
--- local rows, message, code = csv.decode('a,"b\n')
--- code --> "invalid"
--- message --> 'csv.decode: line 1, column 3: unterminated quoted field'
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string, or if `opts` is not a table, or if
--- `delimiter` or `quote` is not a single byte other than a line break, or if
--- they are equal.
---
--- # Notes
---
--- - Values are strings: CSV has no types, so `"42"` stays a string.
--- - A line ends with `\r\n`, `\n` or `\r` outside quotes.
---@param text string
---@param opts? std.csv.decode_options
---@return table[]? rows the rows, or the records with `header`
---@return string? message why it failed, with the line and the column
---@return string? code `invalid`
function csv.decode(text, opts)
  check_string(text, 1, "decode")
  local o = options(opts, "decode")
  local rows, message = parser(o)(text, true)
  if message then return nil, "csv.decode: " .. message, "invalid" end
  local to_record, out = recorder(o), {}
  for _, row in ipairs(rows) do
    local record, err = to_record(row)
    if record == false then return nil, "csv.decode: " .. err, "invalid" end
    if record then out[#out + 1] = record end
  end
  return out
end

--- Returns an iterator over the rows (or records) of CSV text that is read in
--- blocks.
---
--- `source` is a string, or an object whose `read(n)` gives the next text and
--- `nil` at the end, such as a file from [`@std.fs`]. The options are those of
--- [`decode`]. A malformed record ends the rows: see Errors.
---
--- # Examples
---
--- ```lua
--- local got = {}
--- for row in csv.rows("a,b\n1,2\n") do got[#got + 1] = row end
--- got --> {{"a", "b"}, {"1", "2"}}
--- ```
---
--- A file, one record at a time, with a header row:
---
--- ```lua no-run
--- # local fs = require("@std.fs")
--- for row, err in csv.rows(assert(fs.open("big.csv")), { header = true }) do
---   if not row then error(err) end
---   print(row.name)
--- end
--- ```
---
--- # Errors
---
--- Every row before a malformed record is yielded first. The malformed record
--- is yielded as `false, message, code`, and the iteration ends after it:
---
--- - `invalid`: the record is malformed, or with `strict` it has another field
---   count than the header. The message gives the line and the column.
---
--- ```lua
--- local row, message, code = csv.rows('a,"b\n')()
--- row --> false
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `source` is neither a string nor an object with `read`.
---
--- # Notes
---
--- - Reads `source` in blocks of 64 KiB, so a big file takes constant memory.
--- - It does not close `source`: the caller closes a file it opened.
---@param source string|{read: fun(self: any, n: integer): string?} the text, or an object with `read(n)`
---@param opts? std.csv.decode_options
---@return fun(): table|false|nil, string?, string? iterator the next row or record; `false, message, code` for a malformed one
function csv.rows(source, opts)
  local o = options(opts, "rows")
  if type(source) ~= "string" and not (type(source) == "table" or type(source) == "userdata") then
    error("bad argument #1 to 'rows' (string or readable object expected)", 2)
  end
  local feed, to_record = parser(o), recorder(o)
  local pending, index, done, failed = {}, 1, false, false
  local consumed, error_after = false, nil
  local function fill()
    while index > #pending and not done do
      if error_after then
        local message = error_after
        error_after = nil
        return nil, message
      end
      local chunk, final
      if type(source) == "string" then
        chunk, final = consumed and "" or source, true
        consumed = true
      else
        chunk = source:read(CHUNK)
        final = chunk == nil
      end
      local rows, message = feed(chunk or "", final)
      pending, index = rows, 1
      if message then
        error_after = "csv.rows: " .. message
      elseif final then
        done = true
      end
    end
    return true
  end
  return function()
    if failed then return nil end
    while true do
      if index > #pending and error_after then
        failed = true
        local message = error_after
        error_after = nil
        return false, message, "invalid"
      end
      local ok, message = fill()
      if not ok then
        failed = true
        return false, message, "invalid"
      end
      if index > #pending then return nil end
      local row = pending[index]
      index = index + 1
      local record, err = to_record(row)
      if record == false then
        failed = true
        return false, "csv.rows: " .. err, "invalid"
      end
      if record then return record end
    end
  end
end

-- A field as written: quoted only when needed.
local function encode_field(value, o)
  local s = value == nil and "" or tostring(value)
  if s:find("[\r\n]") or s:find(o.delimiter, 1, true) or s:find(o.quote, 1, true) or s:match("^%s") or s:match("%s$") then
    return o.quote .. s:gsub(o.quote:gsub("%p", "%%%0"), o.quote .. o.quote) .. o.quote
  end
  return s
end

local function encode_row(row, o)
  local fields = {}
  local n = table.maxn(row)
  for i = 1, n do fields[i] = encode_field(row[i], o) end
  if n == 1 and fields[1] == "" then fields[1] = o.quote .. o.quote end -- not an empty line
  return table.concat(fields, o.delimiter) .. (o.crlf and "\r\n" or "\n")
end

local function as_list(row, o)
  if not (type(o.header) == "table") then return row end
  local list = {}
  for i, name in ipairs(o.header) do list[i] = row[name] end
  return list
end

---The options of [`encode`].
---@class std.csv.encode_options
---@field delimiter? string the byte between two fields (default `","`)
---@field quote? string the byte that quotes a field (default `'"'`)
---@field header? string[] the field names, written as a first row (default: none)
---@field crlf? boolean `\r\n` line ends, unless `false` (default `true`)
---@field bom? boolean a byte order mark first, when `true` (default `false`)

--- Writes rows as CSV text, with `\r\n` line ends as RFC 4180 asks.
---
--- A row is a list of values, or a record when `header` is a list of field
--- names: the record's values are written in that order. A field is quoted
--- only when it needs quotes: when it holds the delimiter, the quote, a line
--- break, or a space at either end. Values are written with `tostring`, and
--- `nil` is an empty field.
---
--- # Examples
---
--- ```lua
--- csv.encode({ { "a", "b,c" }, { "1", 'say "hi"' } }) --> 'a,"b,c"\r\n1,"say ""hi"""\r\n'
--- ```
---
--- With `header`, the records are written under the field names:
---
--- ```lua
--- csv.encode({ { name = "ann", age = 7 } }, { header = { "name", "age" } }) --> "name,age\r\nann,7\r\n"
--- ```
---
--- # Raises
---
--- Raises if `rows` is not a table, or if `delimiter` or `quote` is not a single
--- byte other than a line break, or if they are equal.
---
--- ```lua should-raise
--- csv.encode({ { "a" } }, { delimiter = "\n" })
--- ```
---
--- # Notes
---
--- - A row with one empty field is written as `""`, so that it is not an empty line.
---@param rows table[] the rows: lists of values, or records with `header`
---@param opts? std.csv.encode_options
---@return string text the CSV text; empty for no rows
function csv.encode(rows, opts)
  if type(rows) ~= "table" then error("bad argument #1 to 'encode' (table expected)", 2) end
  local o = options(opts, "encode")
  local out = {}
  if o.bom then out[1] = BOM end
  if type(o.header) == "table" then out[#out + 1] = encode_row(o.header, o) end
  for _, row in ipairs(rows) do out[#out + 1] = encode_row(as_list(row, o), o) end
  return table.concat(out)
end

--- A writer of CSV rows, from [`writer`]: `write(row)` adds one row to its file.
---
--- # Examples
---
--- ```lua
--- local parts = {}
--- local sink = { write = function(_, s) parts[#parts + 1] = s return true end }
--- local w = csv.writer(sink)
--- w:write({ "a", "b,c" })
--- table.concat(parts) --> 'a,"b,c"\r\n'
--- ```
---@class std.csv.writer
--- Writes one row to the file: a list of values, or a record when the writer has a `header`.
---
--- # Examples
---
--- ```lua
--- local parts = {}
--- local w = csv.writer({ write = function(_, s) parts[#parts + 1] = s return true end })
--- w:write({ "a", "b,c" })
--- table.concat(parts) --> 'a,"b,c"\r\n'
--- ```
---@field write fun(self: std.csv.writer, row: table): true?, string?, string? returns what the file's `write` returns

--- Returns a writer that adds rows to an open file, one `write` call per row.
---
--- With `header` (a list of field names), the header row is written before the
--- first row. A `bom` is written first.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- local out = assert(fs.open("out.csv", "w"))
--- local w = csv.writer(out, { header = { "id", "name" } })
--- assert(w:write({ id = 1, name = "ann" }))
--- out:close()
--- local text = assert(fs.read("out.csv"))
--- text --> "id,name\r\n1,ann\r\n"
--- ```
---
--- # Notes
---
--- - The writer does not close `file`: the caller closes a file it opened.
---@param file {write: fun(self: any, s: string): any} an open file, or any object with `write`
---@param opts? std.csv.encode_options
---@return std.csv.writer writer the writer, whose `write(row)` takes a list or a record
function csv.writer(file, opts)
  local o = options(opts, "writer")
  local first = true
  return {
    write = function(_, row)
      local text = encode_row(as_list(row, o), o)
      if first then
        first = false
        local head = (o.bom and BOM or "") .. (type(o.header) == "table" and encode_row(o.header, o) or "")
        text = head .. text
      end
      return file:write(text)
    end,
  }
end

return csv
