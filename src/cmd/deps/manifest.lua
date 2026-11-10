-- `[dependencies]` of Luna.toml, read and rewritten in place
-- (internals/specs/dependencies.md): only that table's text changes; everything outside
-- it stays byte for byte, entries are sorted by name, one per line, and a
-- comment on an entry's line (and the comment lines right above it) stay
-- with the entry. A table that cannot be edited without losing what the
-- user wrote (inline, dotted keys, an entry over several lines) is E1206.
local fs = require("@std.fs")
local toml = require("@std.toml")
local t = require("luna.cmd.lib.i18n")

local manifest = {}

local FILE = "Luna.toml"

local function not_editable(why)
  return nil, t("[dependencies] in Luna.toml cannot be edited: {why}", { why = why }), "E1206"
end

-- The lines of a text without their line ends, and which of them ended in CRLF.
local function split_lines(text)
  local lines, crs = {}, {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local plain = line:gsub("\r$", "")
    lines[#lines + 1] = plain
    crs[#lines] = plain ~= line
  end
  -- (text ending in a newline: the last piece is empty and stands for nothing)
  if text:sub(-1) == "\n" then
    lines[#lines] = nil
    crs[#crs] = nil
  end
  return lines, crs
end

local ESCAPES = { b = "\b", t = "\t", n = "\n", f = "\f", r = "\r", ['"'] = '"', ["\\"] = "\\" }

local function utf8_of(code)
  if code < 0x80 then return string.char(code) end
  if code < 0x800 then return string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64) end
  if code < 0x10000 then
    return string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
  end
  return string.char(0xF0 + math.floor(code / 262144), 0x80 + math.floor(code / 4096) % 64,
    0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
end

-- Reads a TOML basic or literal string at the start of `s`: the key's text and the rest.
local function read_string(s)
  local quote = s:sub(1, 1)
  if quote == "'" then
    local close = s:find("'", 2, true)
    if not close then return nil end
    return s:sub(2, close - 1), s:sub(close + 1)
  end
  local out, i = {}, 2
  while i <= #s do
    local c = s:sub(i, i)
    if c == "\\" then
      local e = s:sub(i + 1, i + 1)
      if ESCAPES[e] then
        out[#out + 1] = ESCAPES[e]
        i = i + 2
      elseif e == "u" or e == "U" then
        local digits = s:sub(i + 2, i + (e == "u" and 5 or 9))
        if #digits ~= (e == "u" and 4 or 8) or not digits:match("^%x+$") then return nil end
        out[#out + 1] = utf8_of(tonumber(digits, 16))
        i = i + 2 + #digits
      else
        return nil
      end
    elseif c == '"' then
      return table.concat(out), s:sub(i + 1)
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return nil
end

-- The end of a value that starts at `s`: its text, and what follows (a comment, spaces).
-- A string, or an inline table on one line.
local function read_value(s)
  local first = s:sub(1, 1)
  if first == '"' or first == "'" then
    local _, rest = read_string(s)
    if not rest then return nil end
    return s:sub(1, #s - #rest), rest
  end
  if first == "{" then
    local depth, i, quote = 0, 1, nil
    while i <= #s do
      local c = s:sub(i, i)
      if quote then
        if c == "\\" and quote == '"' then i = i + 1 elseif c == quote then quote = nil end
      elseif c == '"' or c == "'" then
        quote = c
      elseif c == "{" then
        depth = depth + 1
      elseif c == "}" then
        depth = depth - 1
        if depth == 0 then return s:sub(1, i), s:sub(i + 1) end
      end
      i = i + 1
    end
    return nil
  end
  return nil
end

-- A table header `[a.b]` or `["a".'b']`, `[[a]]` as an array of tables: its kind and its key path, or nil when
-- the line is not a header (or one this reader cannot follow).
local function header_of(line)
  local body = line:match("^%s*(%[.*)$")
  if not body then return nil end
  local array = body:sub(1, 2) == "[["
  local rest = body:sub(array and 3 or 2)
  local parts = {}
  while true do
    rest = rest:gsub("^%s+", "")
    local key
    local quote = rest:sub(1, 1)
    if quote == '"' or quote == "'" then
      key, rest = read_string(rest)
      if not key then return nil end
    else
      key, rest = rest:match("^([%w_-]+)(.*)$")
      if not key then return nil end
    end
    parts[#parts + 1] = key
    rest = rest:gsub("^%s+", "")
    local c = rest:sub(1, 1)
    if c == "." then
      rest = rest:sub(2)
    elseif c == "]" then
      rest = rest:sub(2)
      if array then
        if rest:sub(1, 1) ~= "]" then return nil end
        rest = rest:sub(2)
      end
      if rest:match("^%s*$") or rest:match("^%s*#") then return array and "array" or "table", parts end
      return nil
    else
      return nil
    end
  end
end

-- Finds the table. -> {first, last} the lines of its entries (first > last when empty), or nil when
-- absent; nil, message, code for a form luna cannot edit.
local function locate(lines)
  local header
  local inline = t("it is written inline or with dotted keys; write a [dependencies] table")
  for i, line in ipairs(lines) do
    local kind, parts = header_of(line)
    local body = line:gsub("%s*#.*$", "")
    if kind then
      if parts[1] == "dependencies" then
        if kind == "table" and #parts == 1 then
          if header then return not_editable(t("the table appears twice")) end
          header = i
        else
          return not_editable(inline)
        end
      end
    elseif body:match("^%s*dependencies%s*[%.=]") or body:match("^%s*%[+%s*dependencies")
      or body:match('^%s*"dependencies"%s*[%.=]') or body:match("^%s*'dependencies'%s*[%.=]")
      or body:match("^%s*[%w_-]+%.dependencies%s*=") then
      return not_editable(inline)
    elseif body:match("^%s*[%w_-]+%s*=%s*{.*[\"']dependencies[\"']") then
      return not_editable(inline)
    end
  end
  if not header then return nil end
  local last = #lines
  for i = header + 1, #lines do
    if lines[i]:match("^%s*%[") then
      last = i - 1
      break
    end
  end
  -- the blank and comment lines at the table's end belong to what follows
  while last > header and lines[last]:match("^%s*$") do last = last - 1 end
  return { header = header, first = header + 1, last = last }
end

-- Parses the entries of the table: {name, value, comment, lead, line, index} in file order (`lead` the indexes
-- of the comment lines above), and `tail`, the indexes of the comment lines after the last entry.
local function entries_of(lines, where)
  local entries, pending, seen = {}, {}, {}
  for i = where.first, where.last do
    local line = lines[i]
    if line:match("^%s*$") or line:match("^%s*#") then
      pending[#pending + 1] = i
    else
      local key, rest
      local indent = line:match("^(%s*)")
      local body = line:sub(#indent + 1)
      if body:sub(1, 1) == '"' or body:sub(1, 1) == "'" then
        key, rest = read_string(body)
      else
        key, rest = body:match("^([%w_-]+)(.*)$")
      end
      if not key then return not_editable(t("line {n} is not a key and a value", { n = i })) end
      local after = rest:match("^%s*=%s*(.*)$")
      if not after then return not_editable(t("line {n} is not a key and a value", { n = i })) end
      local value, tail = read_value(after)
      if not value then return not_editable(t("line {n}: a value on one line was expected", { n = i })) end
      local comment = tail:match("^%s*(#.*)$")
      if tail:match("%S") and not comment then
        return not_editable(t("line {n} has text after the value", { n = i }))
      end
      local name = key
      if seen[name] then
        return not_editable(t("line {n}: {name} is written twice",
          { n = i, name = name }))
      end
      seen[name] = true
      entries[#entries + 1] = { name = name, key = key, value = value, comment = comment, lead = pending, index = i }
      pending = {}
    end
  end
  return entries, pending
end

-- Two decoded values, the same? (arrays and tables by their contents)
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for key, value in pairs(a) do
    if not same(value, b[key]) then return false end
  end
  for key in pairs(b) do
    if a[key] == nil then return false end
  end
  return true
end

-- What a Luna.toml decodes to, apart from [dependencies], and its dependencies by name.
local function view(decoded)
  local rest, dependencies = {}, {}
  for key, value in pairs(decoded) do
    if key == "dependencies" and type(value) == "table" then
      for name, entry in pairs(value) do dependencies[name] = entry end
    else
      rest[key] = value
    end
  end
  return rest, dependencies
end

---Applies changes to the text of a Luna.toml. The result is read back with the TOML decoder: it must
---say what was intended (the same tables outside [dependencies], the dependencies with the changes),
---or nothing is returned.
---@param text string
---@param changes {set?: table<string, string>, remove?: string[]} `set`: name -> the value as TOML text
---@return string? text the new text (the same when nothing changes)
---@return string? message
---@return string? code E1206
function manifest.apply(text, changes)
  local before = toml.decode(text)
  if not before then return not_editable(t("Luna.toml is not valid TOML")) end
  local lines, crs = split_lines(text)
  local where, message, code = locate(lines)
  if where == nil and message then return nil, message, code end
  local entries, tail = {}, {}
  if where then
    entries, tail, code = entries_of(lines, where)
    if not entries then return nil, tail, code end
  end
  local by_name = {}
  for _, entry in ipairs(entries) do by_name[entry.name] = entry end
  local set = {}
  for name, value in pairs(changes.set or {}) do set[name] = value end
  for name, value in pairs(set) do
    local entry = by_name[name]
    if entry then
      if entry.value ~= value or entry.key ~= name then
        entry.value, entry.index = value, nil
      end
    else
      entry = { name = name, key = name, value = value, lead = {} }
      entries[#entries + 1] = entry
      by_name[name] = entry
    end
  end
  for _, name in ipairs(changes.remove or {}) do
    if by_name[name] then
      by_name[name].removed = true
      by_name[name] = nil
    end
  end
  local kept = {}
  for _, entry in ipairs(entries) do
    if not entry.removed then kept[#kept + 1] = entry end
  end
  table.sort(kept, function(a, b) return a.name < b.name end)
  -- the line ending of the new lines: the table's header's, else the file's last line's
  local style = where and crs[where.header] or (#lines > 0 and crs[#lines]) or false
  local block = {}
  local function put_line(index) block[#block + 1] = { text = lines[index], cr = crs[index] } end
  for _, entry in ipairs(kept) do
    for _, index in ipairs(entry.lead) do put_line(index) end
    if entry.index then
      put_line(entry.index)
    else
      block[#block + 1] = {
        text = ('"%s" = %s'):format(entry.name, entry.value) .. (entry.comment and ("  " .. entry.comment) or ""),
        cr = style,
      }
    end
  end
  for _, index in ipairs(tail or {}) do put_line(index) end
  local out = {}
  if where then
    for i = 1, where.header do out[#out + 1] = { text = lines[i], cr = crs[i] } end
    for _, line in ipairs(block) do out[#out + 1] = line end
    for i = where.last + 1, #lines do out[#out + 1] = { text = lines[i], cr = crs[i] } end
  else
    if #block == 0 then return text end
    for i = 1, #lines do out[#out + 1] = { text = lines[i], cr = crs[i] } end
    if #lines > 0 and lines[#lines] ~= "" then out[#out + 1] = { text = "", cr = style } end
    out[#out + 1] = { text = "[dependencies]", cr = style }
    for _, line in ipairs(block) do out[#out + 1] = line end
  end
  local pieces = {}
  for i, line in ipairs(out) do
    local last = i == #out
    pieces[#pieces + 1] = line.text
    if not last or text:sub(-1) == "\n" or not where then pieces[#pieces + 1] = (line.cr and "\r" or "") .. "\n" end
  end
  local result = table.concat(pieces)
  if result == text then return text end
  -- read back: what it says must be what was meant
  local after, why = toml.decode(result)
  if not after then
    return not_editable(t("the result would not be valid TOML ({why})", { why = (why or ""):gsub("^toml%.decode: ", "") }))
  end
  local rest_before, dependencies = view(before)
  for _, name in ipairs(changes.remove or {}) do dependencies[name] = nil end
  for name, value in pairs(set) do
    local decoded = toml.decode("v = " .. value)
    dependencies[name] = decoded and decoded.v
  end
  local rest_after, dependencies_after = view(after)
  if not same(rest_before, rest_after) or not same(dependencies, dependencies_after) then
    return not_editable(t("the result would not say what was meant (a [dependencies] inside a multi-line string?)"))
  end
  return result
end

---Rewrites `[dependencies]` in a project's Luna.toml, only when something changes
---(through a temporary and a rename).
---@param root string
---@param changes {set?: table<string, string>, remove?: string[]}
---@return boolean? changed
---@return string? message
---@return string? code
function manifest.write(root, changes)
  local path = root .. "/" .. FILE
  local text, read_err = fs.read(path)
  if not text then return nil, read_err, "E0001" end
  local updated, message, code = manifest.apply(text, changes)
  if not updated then return nil, message, code end
  if updated == text then return false end
  local ok, write_err = fs.write(path, updated, { atomic = true })
  if not ok then return nil, write_err, "E0002" end
  return true
end

return manifest
