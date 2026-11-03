-- Reads and writes INI files: `key = value` lines under `[section]` headers.
-- [`decode`] reads text into a table, [`encode`] writes a table as text, and
-- [`parse`] reads text into a document that keeps every line. Values are
-- always strings, because INI has no types.
--
-- A document changes only the lines that a program edits. The comments,
-- spacing and order of a file that a person also edits stay as they are.
-- Malformed text is an error: the functions return `nil, message, "invalid"`,
-- and the message names the line.
--
-- # Examples
--
-- ```lua
-- # local fs = require("@std.fs")
-- # assert(fs.write("app.ini", "[server]\nport = 8080 ; the default\n"))
-- local doc = assert(ini.parse(assert(fs.read("app.ini"))))
-- doc:set("server", "port", "9090")
-- doc:get("server", "port") --> "9090"
-- assert(fs.write("app.ini", doc:tostring()))
-- ```

-- Developer notes: a Lua module (internals/specs/std-ini.md).
---@class std.ini
local ini = {}

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function trim(s)
  return (s:match("^%s*(.-)%s*$"))
end

local function options(opts)
  opts = opts or {}
  return {
    root = opts.root or "",
    comments = opts.comments or { ";", "#" },
    separators = opts.separators or { "=", ":" },
    duplicates = opts.duplicates or "last",
  }
end

local function starts_with(s, prefix)
  return s:sub(1, #prefix) == prefix
end

-- The value part of a key line: the value and the inline comment that
-- follows it (with its leading whitespace), or nil and a message.
local function split_value(rest, o)
  local body = rest:match("^%s*(.-)$")
  local lead = rest:sub(1, #rest - #body)
  local quote = body:sub(1, 1)
  if quote == '"' or quote == "'" then
    local close = body:find(quote, 2, true)
    if not close then return nil, "unterminated quote" end
    local after = body:sub(close + 1)
    local spaces = after:match("^%s*")
    local tail = after:sub(#spaces + 1)
    if tail == "" then return body:sub(2, close - 1), lead, body:sub(1, close), after end
    for _, prefix in ipairs(o.comments) do
      if starts_with(tail, prefix) then return body:sub(2, close - 1), lead, body:sub(1, close), after end
    end
    -- Text after the closing quote: the quotes are part of the value.
  end
  -- An inline comment: a comment prefix after whitespace.
  local cut
  for _, prefix in ipairs(o.comments) do
    local i = 1
    while true do
      local at = body:find(prefix, i, true)
      if not at then break end
      if at > 1 and body:sub(at - 1, at - 1):match("%s") then
        if not cut or at < cut then cut = at end
        break
      end
      i = at + 1
    end
  end
  local text = cut and body:sub(1, cut - 1) or body
  local value = trim(text)
  local raw_end = #body - #(cut and body:sub(cut) or "")
  local raw = body:sub(1, raw_end)
  local trailing = raw:match("%s*$")
  return value, lead, raw:sub(1, #raw - #trailing), trailing .. (cut and body:sub(cut) or "")
end

-- The lines of `text` as records: {kind, section, key, value, prefix,
-- suffix, raw}; or nil, message.
local function scan(text, o)
  local lines, section = {}, o.root
  local number = 0
  for raw in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do
    number = number + 1
    local line = trim(raw)
    local record = { raw = raw, section = section }
    local is_comment = false
    for _, prefix in ipairs(o.comments) do
      if starts_with(line, prefix) then is_comment = true end
    end
    if line == "" then
      record.kind = "blank"
    elseif is_comment then
      record.kind = "comment"
    elseif line:sub(1, 1) == "[" then
      local name = line:match("^%[(.*)%]$")
      if not name then return nil, ("line %d: expected ']'"):format(number) end
      section = trim(name)
      record.kind, record.section = "section", section
    else
      local at, sep
      for _, s in ipairs(o.separators) do
        local i = raw:find(s, 1, true)
        if i and (not at or i < at) then at, sep = i, s end
      end
      if not at then return nil, ("line %d: expected key %s value"):format(number, o.separators[1]) end
      local key = trim(raw:sub(1, at - 1))
      if key == "" then return nil, ("line %d: empty key"):format(number) end
      local value, lead, _, suffix = split_value(raw:sub(at + #sep), o)
      if not value then return nil, ("line %d: %s"):format(number, lead) end
      record.kind, record.key, record.value = "key", key, value
      record.prefix = raw:sub(1, at + #sep - 1) .. lead
      record.suffix = suffix
    end
    lines[#lines + 1] = record
  end
  if lines[#lines].kind == "blank" and lines[#lines].raw == "" then lines[#lines] = nil end
  return lines
end

--- The options of [`decode`].
---@class std.ini.decode_options
---@field root? string the name of the section for the keys before any section; default `""`
---@field comments? string[] the characters that start an inline comment; default `";"` and `"#"`
---@field separators? string[] the characters that separate a key from its value; default `"="` and `":"`
---@field duplicates? "last"|"first"|"error"|"list" what a repeated key keeps; `"list"` keeps every value in a list; default `"last"`

--- Reads INI text into a table of `{[section] = {[key] = value}}`.
---
--- Keys before any section go under `opts.root` (`""` by default). A value in
--- quotes is read without the quotes. An inline comment starts after a space:
--- `key = a;b` keeps `a;b`, while `key = a ; note` is `a`.
---
--- # Examples
---
--- ```lua
--- local config = assert(ini.decode("[server]\nport = 8080\n"))
--- config.server.port --> "8080"
--- ```
---
--- With `duplicates = "list"`, the values of a repeated key form a list:
---
--- ```lua
--- local config = assert(ini.decode("hook = a\nhook = b\n", { duplicates = "list" }))
--- config[""].hook --> {"a", "b"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a line is malformed, or a key repeats with `duplicates = "error"`.
---   The message names the line.
---
--- ```lua
--- local config, message, code = ini.decode("[server\nport = 8080\n")
--- code --> "invalid"
--- message --> "ini.decode: line 1: expected ']'"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- # Notes
---
--- - Values are strings: `"no"` and `"8080"` stay strings, so a program converts them.
---@param text string
---@param opts? std.ini.decode_options
---@return table<string, table<string, string|string[]>>? data the sections, with their keys and values
---@return string? message why it failed, with the line number
---@return string? code `invalid`
function ini.decode(text, opts)
  check_string(text, 1, "decode")
  local o = options(opts)
  local lines, message = scan(text, o)
  if not lines then return nil, "ini.decode: " .. message, "invalid" end
  local out = {}
  for number, line in ipairs(lines) do
    if line.kind == "section" then
      out[line.section] = out[line.section] or {}
    elseif line.kind == "key" then
      local t = out[line.section] or {}
      out[line.section] = t
      local old = t[line.key]
      if old == nil then
        t[line.key] = o.duplicates == "list" and { line.value } or line.value
      elseif o.duplicates == "list" then
        old[#old + 1] = line.value
      elseif o.duplicates == "error" then
        return nil, ("ini.decode: line %d: duplicate key %q"):format(number, line.key), "invalid"
      elseif o.duplicates == "last" then
        t[line.key] = line.value
      end
    end
  end
  return out
end

-- A value as it must be written: quoted when it has outer spaces, starts
-- with a quote, or contains a comment prefix.
local function format_value(value, o)
  value = tostring(value)
  local needs = value ~= trim(value) or value:find("^[\"']")
  for _, prefix in ipairs(o.comments) do
    if value:find(prefix, 1, true) then needs = true end
  end
  if not needs then return value end
  if not value:find('"', 1, true) then return '"' .. value .. '"' end
  if not value:find("'", 1, true) then return "'" .. value .. "'" end
  error(("ini: cannot quote a value with both quote characters: %q"):format(value), 3)
end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

--- The options of [`encode`].
---@class std.ini.encode_options
---@field root? string the name of the section for the keys before any section; default `""`

--- Writes a table of `{[section] = {[key] = value}}` as INI text.
---
--- The root section (`opts.root`, `""` by default) comes first, then the other
--- sections, and the keys of each section are sorted by name. Values are
--- written with `tostring`, and a list writes its key once per value. A value
--- is quoted only when it needs quotes.
---
--- # Examples
---
--- ```lua
--- ini.encode({ server = { port = 8080 } }) --> "[server]\nport = 8080\n"
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table, or if a value needs quotes and holds both
--- kinds of quote.
---
--- ```lua should-raise
--- ini.encode({ s = { v = [[ both ' and " ]] } })
--- ```
---
--- # Notes
---
--- - Nothing is escaped, so a value with both kinds of quote cannot be written.
---@param t table the sections, each a table of keys and values
---@param opts? std.ini.encode_options
---@return string text the INI text; empty when `t` has no keys
function ini.encode(t, opts)
  if type(t) ~= "table" then error("bad argument #1 to 'encode' (table expected)", 2) end
  local o = options(opts)
  local out = {}
  local function section(values)
    for _, key in ipairs(sorted_keys(values)) do
      local v = values[key]
      local list = type(v) == "table" and v or { v }
      for _, item in ipairs(list) do
        out[#out + 1] = ("%s = %s"):format(key, format_value(item, o))
      end
    end
  end
  if t[o.root] then section(t[o.root]) end
  for _, name in ipairs(sorted_keys(t)) do
    if name ~= o.root then
      if #out > 0 then out[#out + 1] = "" end
      out[#out + 1] = "[" .. name .. "]"
      section(t[name])
    end
  end
  return #out > 0 and table.concat(out, "\n") .. "\n" or ""
end

--- A document of INI text that keeps every line, from [`parse`].
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\n"))
--- doc:keys("server") --> {"port"}
--- ```
---
--- # Notes
---
--- - Its methods edit the lines in memory: [`tostring`] gives the text, and
---   nothing is written to a file.
---@class std.ini.document
---@field private lines table[]
---@field private o table
---@field private crlf boolean
---@field private final_newline boolean
local Document = {}
Document.__index = Document

--- The options of [`parse`]: those of [`decode`] without `duplicates`.
---@class std.ini.parse_options
---@field root? string the name of the section for the keys before any section; default `""`
---@field comments? string[] the characters that start an inline comment; default `";"` and `"#"`
---@field separators? string[] the characters that separate a key from its value; default `"="` and `":"`

--- Reads INI text into a document that keeps every line of it.
---
--- The document edits with [`set`], [`remove`] and the readers, and
--- [`tostring`] gives the text back. Only the edited lines change, so a
--- comment, a blank line or the spacing of an untouched line stays the same.
--- It takes the options of [`decode`], except `duplicates`: every line stays.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- # assert(fs.write("app.ini", "[server]\nport = 8080 ; the default\n"))
--- local doc = assert(ini.parse(assert(fs.read("app.ini"))))
--- doc:set("server", "port", "9090")
--- assert(fs.write("app.ini", doc:tostring()))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: a line is malformed. The message names the line.
---
--- ```lua
--- local doc, message, code = ini.parse("just words\n")
--- code --> "invalid"
--- message --> "ini.parse: line 1: expected key = value"
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---@param text string
---@param opts? std.ini.parse_options the options of [`decode`] without `duplicates`
---@return std.ini.document? document the document, or nil when the text is invalid
---@return string? message why it failed, with the line number
---@return string? code `invalid`
function ini.parse(text, opts)
  check_string(text, 1, "parse")
  local o = options(opts)
  local lines, message = scan(text, o)
  if not lines then return nil, "ini.parse: " .. message, "invalid" end
  return (setmetatable({ lines = lines, o = o, crlf = text:find("\r\n", 1, true) ~= nil,
    final_newline = text:sub(-1) == "\n" }, Document))
end

--- Returns the value of `key` in `section`, or `nil` when there is none.
---
--- `section` is `""` (or the `root` option) for the keys before any section.
--- A repeated key gives its last value.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\n"))
--- doc:get("server", "port") --> "8080"
--- doc:get("server", "host") --> nil
--- ```
---@param section string the section name; `""` for the keys before any section
---@param key string
---@return string? value the value as text, or nil when there is none
function Document:get(section, key)
  local value
  for _, line in ipairs(self.lines) do
    if line.kind == "key" and line.section == section and line.key == key then value = line.value end
  end
  return value
end

--- Sets `key` in `section` and returns the document.
---
--- An existing key keeps its line, its spacing and its inline comment. A new
--- key goes after the last key of its section, and a new section goes at the
--- end of the document.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080 ; the default\n"))
--- doc:set("server", "port", 9090)
--- doc:tostring() --> "[server]\nport = 9090 ; the default\n"
--- ```
---
--- # Raises
---
--- Raises if `value` needs quotes and holds both kinds of quote.
---@param section string
---@param key string
---@param value any the value, written with `tostring`
---@return std.ini.document self the same document
function Document:set(section, key, value)
  local formatted = format_value(value, self.o)
  local last_key, header
  for i, line in ipairs(self.lines) do
    if line.kind == "key" and line.section == section and line.key == key then
      line.value = tostring(value)
      line.raw = line.prefix .. formatted .. line.suffix
      return self
    end
    if line.section == section then
      if line.kind == "key" then last_key = i end
      if line.kind == "section" then header = i end
    end
  end
  local record = {
    kind = "key",
    section = section,
    key = key,
    value = tostring(value),
    prefix = key .. " " .. self.o.separators[1] .. " ",
    suffix = "",
  }
  record.raw = record.prefix .. formatted
  local at = last_key or header
  if not at and section == self.o.root then
    at = 0
    for i, line in ipairs(self.lines) do
      if line.kind == "section" then break end
      if line.kind ~= "blank" then at = i end
    end
  end
  if at then
    table.insert(self.lines, at + 1, record)
  else
    local n = #self.lines
    if n > 0 and self.lines[n].kind ~= "blank" then
      self.lines[n + 1] = { kind = "blank", raw = "", section = self.lines[n].section }
    end
    self.lines[#self.lines + 1] = { kind = "section", section = section, raw = "[" .. section .. "]" }
    self.lines[#self.lines + 1] = record
  end
  return self
end

--- Removes `key` from `section` and returns the document.
---
--- Every line of the key goes. With no `key`, the whole section goes, with its
--- lines; the root section cannot be removed that way. A removed section leaves
--- no doubled blank lines.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\nhost = example.com\n"))
--- doc:remove("server", "host")
--- doc:tostring() --> "[server]\nport = 8080\n"
--- ```
---@param section string
---@param key? string the key to remove; the whole section when nil
---@return std.ini.document self the same document
function Document:remove(section, key)
  local kept = {}
  for _, line in ipairs(self.lines) do
    local drop
    if key == nil then
      drop = line.section == section and section ~= self.o.root
    else
      drop = line.kind == "key" and line.section == section and line.key == key
    end
    if not drop then kept[#kept + 1] = line end
  end
  -- A removed section leaves no doubled blank lines behind.
  if key == nil then
    local compact = {}
    for _, line in ipairs(kept) do
      local previous = compact[#compact]
      if not (line.kind == "blank" and previous and previous.kind == "blank") then compact[#compact + 1] = line end
    end
    kept = compact
  end
  self.lines = kept
  return self
end

--- Returns the names of the `[section]` headers, in the order of the document.
---
--- The keys before any section are not a section, so they are not listed.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\n[cache]\nsize = 1\n"))
--- doc:sections() --> {"server", "cache"}
--- ```
---@return string[] names the section names, in order
function Document:sections()
  local out, seen = {}, {}
  for _, line in ipairs(self.lines) do
    if line.kind == "section" and not seen[line.section] then
      seen[line.section] = true
      out[#out + 1] = line.section
    end
  end
  return out
end

--- Returns the keys of `section`, in the order of the document.
---
--- A key that appears twice is listed once.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\nhost = example.com\n"))
--- doc:keys("server") --> {"port", "host"}
--- ```
---@param section string the section name; `""` for the keys before any section
---@return string[] keys the key names, in order
function Document:keys(section)
  local out, seen = {}, {}
  for _, line in ipairs(self.lines) do
    if line.kind == "key" and line.section == section and not seen[line.key] then
      seen[line.key] = true
      out[#out + 1] = line.key
    end
  end
  return out
end

--- Returns the document as text, with the line endings of the original.
---
--- A document that was read with CRLF line endings writes CRLF.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\r\nport = 8080\r\n"))
--- doc:set("server", "port", 9090)
--- doc:tostring() --> "[server]\r\nport = 9090\r\n"
--- ```
---@return string text the document's lines, joined and ended as the original
function Document:tostring()
  local out = {}
  for i, line in ipairs(self.lines) do out[i] = line.raw end
  local newline = self.crlf and "\r\n" or "\n"
  local text = table.concat(out, newline)
  if self.final_newline and #out > 0 then text = text .. newline end
  return text
end

--- Returns the document's text, the same as its `tostring` method.
---
--- # Examples
---
--- ```lua
--- local doc = assert(ini.parse("[server]\nport = 8080\n"))
--- tostring(doc) --> "[server]\nport = 8080\n"
--- ```
Document.__tostring = Document.tostring

return ini
