-- Reads and writes zip archives: stored and deflated entries, zip64, data
-- descriptors, Unix modes and Info-ZIP's extended timestamp. A zip is read at
-- random, from a path or from a string, so its entries can be read in any order.
--
-- [`reader`] and [`open`] read an archive; [`writer`] writes one. [`extract`] and
-- [`list`] handle a whole archive at once. Errors are returned as
-- `nil, message, code`: a damaged archive is `invalid`, and an entry this module
-- does not read (encrypted, for example) is `unsupported`.
--
-- # Examples
--
-- ```lua
-- local z = assert(zip.writer())
-- assert(z:add("hello.txt", "Hello\n"))
-- local r = assert(zip.reader(assert(z:finish())))
-- local entry = assert(r:find("hello.txt"))
-- entry:read_all() --> "Hello\n"
-- ```
--
-- # Topics
--
-- ## Reading
-- - [`reader`]
-- - [`open`]
--
-- ## Writing
-- - [`writer`]
--
-- ## Whole archives
-- - [`extract`]
-- - [`list`]

-- Developer notes: a Lua module over @std.compress.deflate, @std.hash (CRC-32),
-- @std.fs and the internal parts of @std.archive (internals/specs/std-archive.md).

local extract = require("@std.archive.internal.extract")
local output = require("@std.archive.internal.output")
local source = require("@std.archive.internal.source")
local deflate = require("@std.compress.deflate")
local fs = require("@std.fs")
local hash = require("@std.hash")

---@class std.archive.zip
local zip = {}

local MAX = 1024 * 1024 * 1024
local ENTRIES = 100000
local READ_ALL = 64 * 1024 * 1024
local LINK_MAX = 4096
-- The end record (22 bytes) and its comment (at most 65535) end the data.
local TAIL = 22 + 65535
-- End records tried, from the end (each may parse a whole directory: a
-- tail full of fake ones would otherwise cost an hour).
local CANDIDATES = 3

local le = source.le

local function bad(func, message, level)
  error(("bad argument to 'archive.zip.%s' (%s)"):format(func, message), (level or 2) + 1)
end

local function options(opts, allowed, func)
  if opts == nil then return {} end
  if type(opts) ~= "table" then bad(func, "options: a table expected", 3) end
  for key in pairs(opts) do
    if not allowed[key] then bad(func, ("unknown option '%s'"):format(tostring(key)), 3) end
  end
  return opts
end

local function limit_of(opts, key, default, func)
  local value = opts[key]
  if value == nil then return default end
  if value == false then return nil end
  if type(value) ~= "number" or value % 1 ~= 0 or value < 1 then
    bad(func, ("%s: a positive integer or false expected, got %s"):format(key, tostring(value)), 3)
  end
  return value
end

-- Random access ----------------------------------------------------------------------

-- Bytes [at, at + n) of the archive (0-based `at`), maybe fewer at its end;
-- or nil, message, code.
local function string_access(data)
  return { size = #data, read_at = function(_, at, n) return data:sub(at + 1, at + n) end }
end

local function file_access(file)
  local size, message, code = file:seek(0, "end")
  if not size then return nil, message, code end
  return {
    size = size,
    file = file,
    read_at = function(_, at, n)
      local ok, m, c = file:seek(at, "set")
      if not ok then return nil, m, c end
      if n == 0 then return "" end
      local data
      data, m, c = file:read(n)
      if data == nil then
        if m then return nil, m, c end
        return ""
      end
      return data
    end,
  }
end

-- Dates --------------------------------------------------------------------------------

-- Days from 1970-01-01 to a civil date (proleptic Gregorian).
local function days_from_civil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

-- A DOS date and time, read as UTC (as luna writes them).
local function dos_time(date, time)
  local year, month, day = 1980 + math.floor(date / 512), math.floor(date / 32) % 16, date % 32
  month = math.max(1, math.min(12, month))
  day = math.max(1, day)
  local h, m, s = math.floor(time / 2048), math.floor(time / 32) % 64, (time % 32) * 2
  return days_from_civil(year, month, day) * 86400 + h * 3600 + m * 60 + s
end

-- Reading ----------------------------------------------------------------------------

--- A reader of zip entries, from [`reader`] or [`open`]. Its entries can be read in any order.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "a"))
--- local r = assert(zip.reader(assert(z:finish())))
--- r:find("a.txt").size --> 1
--- ```
---
--- # Notes
---
--- - The directory is read when the reader is made, so [`next`] and [`entries`] do
---   not fail.
---@class std.archive.zip.reader
---@field package access table
---@field package list std.archive.entry[]
---@field package by_name table<string, std.archive.entry>
---@field package at integer
---@field package max integer?
---@field package through integer
---@field package file std.fs.file?
local Reader = {}
Reader.__index = Reader

local Entry = {}

-- A symlink's target, read from its data when first asked for (opening a
-- reader reads no data): the target, or nil (the failure kept in
-- `_link_err`).
local function link_of(e)
  local failure = rawget(e, "_link_err")
  if failure then return nil end
  local target, message, code
  if e._usize > LINK_MAX then
    message, code = ("archive.zip: %q: a link target past %d bytes"):format(e.name, LINK_MAX), "invalid"
  else
    target, message, code = e:read_all()
    rawset(e, "_read", nil)
    if target and (target == "" or target:find("%z")) then
      target, message, code = nil, ("archive.zip: %q: a link target empty or with a NUL"):format(e.name), "invalid"
    end
  end
  if not target then
    rawset(e, "_link_err", { message, code })
    return nil
  end
  rawset(e, "link", target)
  return target
end

Entry.__index = function(e, key)
  if key == "link" and rawget(e, "kind") == "symlink" then return link_of(e) end
  return Entry[key]
end

local function err(message, code) return nil, "archive.zip: " .. message, code end

-- The extra fields of a header: a table of id -> data.
local function extras(data)
  local fields, at = {}, 1
  while at + 3 <= #data do
    local id, size = le(data, at, 2), le(data, at + 2, 2)
    if at + 3 + size > #data then break end
    fields[id] = fields[id] or data:sub(at + 4, at + 3 + size)
    at = at + 4 + size
  end
  return fields
end

-- One central directory entry at `at` (0-based offset): the entry and the
-- offset after it, or nil, message, code.
local function central_entry(access, at, limit)
  local fixed, message, code = access:read_at(at, 46)
  if not fixed then return nil, message, code end
  if #fixed < 46 or fixed:sub(1, 4) ~= "PK\1\2" then return err("a damaged central directory", "invalid") end
  local name_len, extra_len, comment_len = le(fixed, 29, 2), le(fixed, 31, 2), le(fixed, 33, 2)
  local after = at + 46 + name_len + extra_len + comment_len
  if after > limit then return err("a damaged central directory", "invalid") end
  local var
  var, message, code = access:read_at(at + 46, name_len + extra_len)
  if not var then return nil, message, code end
  if #var < name_len + extra_len then return err("a damaged central directory", "invalid") end
  local made_by, flags, method = le(fixed, 5, 2), le(fixed, 9, 2), le(fixed, 11, 2)
  local e = {
    name = var:sub(1, name_len),
    _raw_name = var:sub(1, name_len),
    _flags = flags,
    _method = method,
    _crc = le(fixed, 17, 4),
    _csize = le(fixed, 21, 4),
    _usize = le(fixed, 25, 4),
    _offset = le(fixed, 43, 4),
    _os = math.floor(made_by / 256),
    _disk = le(fixed, 35, 2),
    _attr = le(fixed, 39, 4),
  }
  local fields = extras(var:sub(name_len + 1))
  local z64 = fields[1]
  if z64 then
    local p = 1
    for _, key in ipairs({ "_usize", "_csize", "_offset" }) do
      if e[key] == 0xFFFFFFFF then
        if p + 7 > #z64 then return err(("%q: a damaged zip64 field"):format(e.name), "invalid") end
        local high = le(z64, p + 4, 4)
        if high >= 2 ^ 21 then return err("a number past 2^53", "unsupported") end
        e[key] = le(z64, p, 4) + high * 2 ^ 32
        p = p + 8
      end
    end
  end
  if e._disk ~= 0 and e._disk ~= 0xFFFF then return err("a multi-disk archive", "unsupported") end
  local mtime = dos_time(le(fixed, 15, 2), le(fixed, 13, 2))
  local ut = fields[0x5455]
  if ut and #ut >= 5 and ut:byte(1) % 2 == 1 then
    mtime = le(ut, 2, 4)
    if mtime >= 2 ^ 31 then mtime = mtime - 2 ^ 32 end
  end
  e.mtime = mtime
  local unix = e._os == 3 and math.floor(e._attr / 65536) or nil
  local kind = "file"
  if e.name:sub(-1) == "/" then
    kind = "dir"
  elseif unix and math.floor(unix / 4096) == 4 then -- S_IFDIR
    kind = "dir"
    e.name = e.name .. "/"
  elseif unix and math.floor(unix / 4096) == 10 then -- S_IFLNK
    kind = "symlink"
  end
  e.kind = kind
  e.size = kind == "file" and e._usize or 0
  if unix and unix % 4096 ~= 0 then
    e.mode = ("%03o"):format(unix % 4096)
  else
    e.mode = kind == "dir" and "755" or (kind == "symlink" and "777" or "644")
  end
  return e, after
end

-- The local header of `e`: where its data starts (0-based), checked against
-- the directory; or nil, message, code.
local function local_header(access, e, shift)
  local at = e._offset + shift
  local fixed, message, code = access:read_at(at, 30)
  if not fixed then return nil, message, code end
  if #fixed < 30 or fixed:sub(1, 4) ~= "PK\3\4" then
    return err(("%q: no local header where the directory says"):format(e.name), "invalid")
  end
  local flags, method = le(fixed, 7, 2), le(fixed, 9, 2)
  local name_len, extra_len = le(fixed, 27, 2), le(fixed, 29, 2)
  local var
  var, message, code = access:read_at(at + 30, name_len + extra_len)
  if not var then return nil, message, code end
  if var:sub(1, name_len) ~= e._raw_name then
    return err(("%q: the local header names another file"):format(e.name), "invalid")
  end
  if method ~= e._method or flags % 2 ~= e._flags % 2 or math.floor(flags / 8) % 2 ~= math.floor(e._flags / 8) % 2 then
    return err(("%q: the local header disagrees with the directory"):format(e.name), "invalid")
  end
  if math.floor(flags / 8) % 2 == 0 then
    local crc, csize, usize = le(fixed, 15, 4), le(fixed, 19, 4), le(fixed, 23, 4)
    local z64 = extras(var:sub(name_len + 1))[1]
    if z64 and usize == 0xFFFFFFFF and #z64 >= 8 then usize = le(z64, 1, 4) + le(z64, 5, 4) * 2 ^ 32 end
    if z64 and csize == 0xFFFFFFFF and #z64 >= 16 then csize = le(z64, 9, 4) + le(z64, 13, 4) * 2 ^ 32 end
    if crc ~= e._crc or csize ~= e._csize or usize ~= e._usize then
      return err(("%q: the local header disagrees with the directory"):format(e.name), "invalid")
    end
  end
  return at + 30 + name_len + extra_len
end

-- Finds the end record: the zip's facts, or nil, message, code.
local function end_record(access)
  local size = access.size
  if size < 22 then return err("not a zip archive (too short)", "invalid") end
  local from = math.max(0, size - TAIL)
  local tail, message, code = access:read_at(from, size - from)
  if not tail then return nil, message, code end
  local candidates = {}
  local at = #tail - 21
  while at >= 1 do
    if tail:sub(at, at + 3) == "PK\5\6" and at + 21 + le(tail, at + 20, 2) == #tail then
      candidates[#candidates + 1] = from + at - 1
      if #candidates == CANDIDATES then break end
    end
    at = at - 1
  end
  if #candidates == 0 then return err("not a zip archive (no end record)", "invalid") end
  local found = {}
  for _, pos in ipairs(candidates) do
    local rec = tail:sub(pos - from + 1, pos - from + 22)
    local z = {
      eocd = pos,
      disk = le(rec, 5, 2),
      cd_disk = le(rec, 7, 2),
      count_disk = le(rec, 9, 2),
      count = le(rec, 11, 2),
      cd_size = le(rec, 13, 4),
      cd_offset = le(rec, 17, 4),
      cd_end = pos,
    }
    -- zip64: its locator right before the end record
    if pos >= 20 then
      local loc = access:read_at(pos - 20, 20)
      if loc and loc:sub(1, 4) == "PK\6\7" then
        local z64_at = le(loc, 9, 4) + le(loc, 13, 4) * 2 ^ 32
        local rec64 = access:read_at(z64_at, 56)
        if not (rec64 and rec64:sub(1, 4) == "PK\6\6") and pos >= 76 then
          z64_at = pos - 76 -- a stub moved it: where it must be
          rec64 = access:read_at(z64_at, 56)
        end
        if not (rec64 and #rec64 == 56 and rec64:sub(1, 4) == "PK\6\6") then
          found[#found + 1] = { nil, "archive.zip: a damaged zip64 end record", "invalid" }
          z = nil
        else
          if le(rec64, 17, 4) ~= 0 or le(rec64, 21, 4) ~= 0 then z.disk = 1 end
          local function n8(i)
            local high = le(rec64, i + 4, 4)
            if high >= 2 ^ 21 then return nil end
            return le(rec64, i, 4) + high * 2 ^ 32
          end
          z.count, z.count_disk = n8(33), n8(25)
          z.cd_size, z.cd_offset = n8(41), n8(49)
          z.cd_end = z64_at
          if not (z.count and z.cd_size and z.cd_offset and z.count_disk) then
            found[#found + 1] = { nil, "archive.zip: a number past 2^53", "unsupported" }
            z = nil
          end
        end
      end
    end
    if z then
      if z.disk ~= 0 or z.cd_disk ~= 0 or z.count_disk ~= z.count then
        found[#found + 1] = { nil, "archive.zip: a multi-disk archive", "unsupported" }
      else
        z.shift = z.cd_end - z.cd_size - z.cd_offset
        if z.shift < 0 or z.cd_size < z.count * 46 then
          found[#found + 1] = { nil, "archive.zip: a damaged end record", "invalid" }
        else
          found[#found + 1] = { z }
        end
      end
    end
  end
  return found
end

local function parse(access, entries_max)
  local found, message, code = end_record(access)
  if not found then return nil, message, code end
  local last = { nil, "archive.zip: a damaged end record", "invalid" }
  for _, f in ipairs(found) do
    local z = f[1]
    if not z then
      last = f
    else
      if entries_max and z.count > entries_max then
        return err(("more than %d entries"):format(entries_max), "too_long")
      end
      local list, by_name = {}, {}
      local at, limit = z.cd_offset + z.shift, z.cd_end
      local failure
      for i = 1, z.count do
        local e, after, c = central_entry(access, at, limit)
        if not e then
          failure = { nil, after, c }
          break
        end
        at = after
        list[i] = e
      end
      if not failure and at ~= limit then
        failure = { err("a damaged central directory", "invalid") }
      end
      if not failure then
        -- names, local headers, data ranges
        local ranges = {}
        for _, e in ipairs(list) do
          if by_name[e.name] then
            return err(("%q twice in the directory"):format(e.name), "invalid")
          end
          by_name[e.name] = e
        end
        for _, e in ipairs(list) do
          local start, m, c = local_header(access, e, z.shift)
          if not start then return nil, m, c end
          e._start = start
          local stop = start + e._csize
          if stop > z.cd_offset + z.shift then
            return err(("%q: its data runs into the central directory"):format(e.name), "invalid")
          end
          ranges[#ranges + 1] = { e._offset + z.shift, stop }
        end
        table.sort(ranges, function(a, b) return a[1] < b[1] end)
        for i = 2, #ranges do
          if ranges[i][1] < ranges[i - 1][2] then return err("overlapping entries", "invalid") end
        end
        return list, by_name
      end
      last = failure
    end
  end
  return last[1], last[2], last[3]
end

local function new_reader(access, opts, func)
  opts = options(opts, { max = true, entries = true }, func)
  local max, entries_max = limit_of(opts, "max", MAX, func), limit_of(opts, "entries", ENTRIES, func)
  local list, by_name, code = parse(access, entries_max)
  if not list then return nil, by_name, code end
  local self = setmetatable({
    access = access,
    list = list,
    by_name = by_name,
    at = 0,
    max = max,
    through = 0,
    file = access.file,
  }, Reader)
  for _, e in ipairs(list) do
    e._reader = self
    setmetatable(e, Entry)
  end
  return self
end

--- Returns the next entry in the order of the directory, or `nil` at the end.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "a"))
--- assert(z:add("b.txt", "bb"))
--- local r = assert(zip.reader(assert(z:finish())))
--- r:next().name --> "a.txt"
--- r:next().size --> 2
--- r:next() --> nil
--- ```
---@return std.archive.entry|nil entry the next entry, or nil at the end
function Reader:next()
  self.at = self.at + 1
  return self.list[self.at]
end

--- Returns an iterator over the entries, in the order of the directory.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "a"))
--- assert(z:add("b.txt", "bb"))
--- local names = {}
--- for entry in assert(zip.reader(assert(z:finish()))):entries() do
---   names[#names + 1] = entry.name
--- end
--- names --> {"a.txt", "b.txt"}
--- ```
---@return fun(): std.archive.entry? iterator the next entry, or nil at the end
function Reader:entries()
  local i = 0
  return function()
    i = i + 1
    return self.list[i]
  end
end

--- Returns the entry named `name`, as it is stored, or `nil, message, code`.
---
--- An entry found this way can be read at any time, in any order.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("docs/a.txt", "a"))
--- local r = assert(zip.reader(assert(z:finish())))
--- r:find("docs/a.txt").size --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: no entry has that name.
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "a"))
--- local r = assert(zip.reader(assert(z:finish())))
--- local entry, message, code = r:find("nope.txt")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string.
---@param name string the name as it is stored in the archive
---@return std.archive.entry|nil entry the entry
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Reader:find(name)
  if type(name) ~= "string" then bad("reader:find", "name: a string expected") end
  local e = self.by_name[name]
  if not e then return err(("%q: no such entry"):format(name), "not_found") end
  return e
end

--- Closes the file that [`open`] opened. A reader of [`reader`] has no file, so this
--- does nothing for it.
---
--- Closing a reader twice does nothing.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer("close.zip"))
--- assert(z:add("x.txt", "x"))
--- assert(z:finish())
--- local r = assert(zip.open("close.zip"))
--- r:find("x.txt").size --> 1
--- r:close()
--- ```
function Reader:close()
  if self.file then
    self.file:close()
    self.file = nil
  end
end

-- An entry's data, a piece at a time: its state while read.
local function start(self)
  local reader = self._reader
  if self.kind == "dir" then return { done = true } end
  if self._flags % 2 == 1 or math.floor(self._flags / 64) % 2 == 1 or math.floor(self._flags / 8192) % 2 == 1 then
    return nil, "archive.zip: " .. ("%q: encrypted"):format(self.name), "unsupported"
  end
  if math.floor(self._flags / 32) % 2 == 1 then
    return nil, "archive.zip: " .. ("%q: patched data"):format(self.name), "unsupported"
  end
  if self._method ~= 0 and self._method ~= 8 then
    return nil, "archive.zip: " .. ("%q: compression method %d"):format(self.name, self._method), "unsupported"
  end
  if reader.max and self._usize > reader.max - reader.through then
    return nil, "archive.zip: " .. ("%q: %d bytes, past what is left of max"):format(self.name, self._usize),
      "too_long"
  end
  reader.through = reader.through + self._usize
  return {
    pos = self._start,
    left = self._csize,
    produced = 0,
    crc = 0,
    dec = self._method == 8 and deflate.decompressor({ max = false }) or nil,
    raw = "",
    from = 1,
  }
end

local function finish_check(self, state)
  if state.dec then
    if not state.ended then return err(("%q: the compressed data ends early"):format(self.name), "invalid") end
  end
  if state.produced ~= self._usize then
    return err(("%q: %d bytes, not the %d its header says"):format(self.name, state.produced, self._usize), "invalid")
  end
  if state.crc ~= self._crc then return err(("%q: a wrong CRC-32"):format(self.name), "invalid") end
  state.done = true
  return true
end

--- Returns up to `n` bytes of the entry's data, or `nil` at its end.
---
--- The size and the CRC-32 of the data are checked at the end: a mismatch is
--- `invalid`.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "Hello\n"))
--- local entry = assert(assert(zip.reader(assert(z:finish()))):find("a.txt"))
--- entry:read(3) --> "Hel"
--- entry:read(100) --> "lo\n"
--- entry:read(1) --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data does not match its size or its CRC-32, or it ends early.
--- - `unsupported`: the entry is encrypted, or it uses a compression method this
---   module does not read.
---
--- # Raises
---
--- Raises if `n` is not a positive integer.
---@param n integer the most bytes to return
---@return string? data the data, or nil at the end of the entry
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Entry:read(n)
  if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then error("archive.zip: entry:read: a positive size expected", 2) end
  local state = rawget(self, "_read")
  if not state then
    local message, code
    state, message, code = start(self)
    if not state then return nil, message, code end
    self._read = state
  end
  if state.failure then return nil, state.failure[1], state.failure[2] end
  local function failed(message, code)
    state.failure = { message, code }
    return nil, message, code
  end
  while not state.done do
    local access = self._reader.access
    if state.extra then
      local piece = state.extra
      if #piece > n then
        state.extra = piece:sub(n + 1)
        return piece:sub(1, n)
      end
      state.extra = nil
      return piece
    end
    if not state.dec then
      if state.left == 0 then
        local ok, message, code = finish_check(self, state)
        if not ok then return failed(message, code) end
        return nil
      end
      local piece, message, code = access:read_at(state.pos, math.min(n, state.left, source.CHUNK))
      if not piece then return failed(message, code) end
      if #piece == 0 then return failed("archive.zip: " .. ("%q: the data ends early"):format(self.name), "truncated") end
      state.pos, state.left = state.pos + #piece, state.left - #piece
      state.produced = state.produced + #piece
      state.crc = hash.crc32(piece, state.crc) --[[@as integer]]
      if state.produced > self._usize then
        return failed("archive.zip: " .. ("%q: more data than its header says"):format(self.name), "invalid")
      end
      return piece
    end
    if state.from > #state.raw then
      if state.ended and state.left > 0 then
        return failed("archive.zip: " .. ("%q: data after the end of its compressed stream"):format(self.name),
          "invalid")
      end
      if state.ended or state.left == 0 then
        local ok, message, code = finish_check(self, state)
        if not ok then return failed(message, code) end
        return nil
      end
      local piece, message, code = access:read_at(state.pos, math.min(state.left, source.CHUNK))
      if not piece then return failed(message, code) end
      if #piece == 0 then return failed("archive.zip: " .. ("%q: the data ends early"):format(self.name), "truncated") end
      state.pos, state.left = state.pos + #piece, state.left - #piece
      state.raw, state.from = piece, 1
    end
    if state.ended then
      return failed("archive.zip: " .. ("%q: data after the end of its compressed stream"):format(self.name),
        "invalid")
    end
    local piece, next, status = state.dec:_step(state.raw, state.from --[[@as integer]])
    if not piece then
      return failed("archive.zip: " .. ("%q: "):format(self.name)
        .. next:gsub("^compress%.[%w.]+: ", ""), status)
    end
    local progress = next > state.from or #piece > 0
    state.from = next
    if status == "end" then
      state.ended = true
    elseif not progress and status ~= "input" then
      return failed("archive.zip: " .. ("%q: the compressed data cannot go on"):format(self.name), "invalid")
    end
    if #piece > 0 then
      state.produced = state.produced + #piece
      if state.produced > self._usize then
        return failed("archive.zip: " .. ("%q: more data than its header says"):format(self.name), "invalid")
      end
      state.crc = hash.crc32(piece, state.crc) --[[@as integer]]
      if #piece > n then
        state.extra = piece:sub(n + 1)
        piece = piece:sub(1, n)
      end
      return piece
    end
  end
  return nil
end

---The options of [`read_all`].
---@class std.archive.zip.read_all_options
---@field max? integer|false the most bytes to read; `false` for no limit (default 64 MiB)

--- Returns the whole data of the entry, at most `opts.max` bytes.
---
--- The default limit is 64 MiB. An entry bigger than the limit is `too_long`
--- before any of its data is read. `max = false` removes the limit.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("a.txt", "Hello\n"))
--- local entry = assert(assert(zip.reader(assert(z:finish()))):find("a.txt"))
--- entry:read_all() --> "Hello\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `too_long` for an entry bigger than the limit, and
--- the codes of `read` for damaged data.
---
--- # Raises
---
--- Raises if `opts` is not a table with a valid `max`.
---@param opts? std.archive.zip.read_all_options
---@return string? data the whole data
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Entry:read_all(opts)
  opts = options(opts, { max = true }, "entry:read_all")
  local max = limit_of(opts, "max", READ_ALL, "entry:read_all")
  if max and self._usize > max then
    return err(("%q: %d bytes, more than %d"):format(self.name, self._usize, max), "too_long")
  end
  local out = {}
  while true do
    local piece, message, code = self:read(source.CHUNK)
    if not piece then
      if message then return nil, message, code end
      return table.concat(out)
    end
    out[#out + 1] = piece
  end
end

---The options of [`reader`], [`open`] and [`list`].
---@class std.archive.zip.open_options
---@field max? integer|false the most bytes it reads; `false` for no limit (default 1 GiB)
---@field entries? integer|false the most headers it reads; `false` for no limit (default 100 000)

--- Returns a reader of zip `data`: the bytes of an archive, in a string.
---
--- A zip is read at random, so the whole archive must be in memory: a stream is
--- not accepted. The reader reads the directory now, and an entry's data when it
--- is asked for. [`open`] reads a file the same way.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("META-INF/MANIFEST.MF", "Manifest-Version: 1.0\n"))
--- local r = assert(zip.reader(assert(z:finish())))
--- local entry = assert(r:find("META-INF/MANIFEST.MF"))
--- entry:read_all() --> "Manifest-Version: 1.0\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `data` is not a zip archive:
---
--- - `invalid`: the end record is missing or wrong, or the directory does not hold
---   together.
--- - `unsupported`: the archive uses a feature this module does not read.
---
--- ```lua
--- local r, message, code = zip.reader("text, not a zip archive")
--- code --> "invalid"
--- ```
---
--- # Raises
---
--- Raises if `data` is not a string.
---
--- # Notes
---
--- - A reader reads at most 1 GiB of data and 100 000 entries, unless `opts.max` or
---   `opts.entries` says otherwise (`false` for no limit).
---@param data string the archive's bytes
---@param opts? std.archive.zip.open_options
---@return std.archive.zip.reader|nil reader the reader, or nil when `data` is not a zip archive
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function zip.reader(data, opts)
  if type(data) ~= "string" then
    error(("bad argument #1 to 'archive.zip.reader' (string expected, got %s)"):format(type(data)), 2)
  end
  return new_reader(string_access(data), opts, "reader")
end

--- Returns a reader of the zip archive at `path`, or `nil, message, code`.
---
--- The file is read at random and stays open until the reader's `close`. Its
--- directory is read now.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer("pkg.zip"))
--- assert(z:add("README.md", "# pkg\n"))
--- assert(z:finish())
--- local r = assert(zip.open("pkg.zip"))
--- r:find("README.md").size --> 6
--- r:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `not_found` for a missing file, `permission` for one
--- that cannot be read, and the codes of [`reader`] for a file that is not a zip archive.
---
--- # Raises
---
--- Raises if `path` is not a string.
---@param path string the archive's path
---@param opts? std.archive.zip.open_options
---@return std.archive.zip.reader|nil reader the reader, or nil when the file cannot be read
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function zip.open(path, opts)
  if type(path) ~= "string" then
    error(("bad argument #1 to 'archive.zip.open' (string expected, got %s)"):format(type(path)), 2)
  end
  local file, message, code = fs.open(path, "r")
  if not file then return nil, message, code end
  local access
  access, message, code = file_access(file)
  if not access then
    file:close()
    return nil, message, code
  end
  local r
  r, message, code = new_reader(access, opts, "open")
  if not r then file:close() end
  return r, message, code
end

-- Writing ----------------------------------------------------------------------------

local bytes = source.le_bytes
local U32 = 0xFFFFFFFF
-- DOS times hold 1980-01-01 to 2107-12-31 (2-second steps).
local DOS_MIN, DOS_MAX = 315532800, 4354819198
-- add_file reads a file whole up to this size (store or deflate, its sizes
-- in the local header); larger ones stream with a data descriptor.
local WHOLE = 16 * 1024 * 1024

-- A civil date from days since 1970-01-01.
local function civil_from_days(z)
  z = z + 719468
  local era = math.floor(z / 146097)
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local y = yoe + era * 400
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local d = doy - math.floor((153 * mp + 2) / 5) + 1
  local m = mp < 10 and mp + 3 or mp - 9
  if m <= 2 then y = y + 1 end
  return y, m, d
end

-- The DOS time and date of `mtime` (UTC, clamped to what DOS holds).
local function dos_of(mtime)
  mtime = math.max(DOS_MIN, math.min(DOS_MAX, mtime))
  local days = math.floor(mtime / 86400)
  local secs = mtime - days * 86400
  local y, m, d = civil_from_days(days)
  local time = math.floor(secs / 3600) * 2048 + math.floor(secs % 3600 / 60) * 32 + math.floor(secs % 60 / 2)
  return time, (y - 1980) * 512 + m * 32 + d
end

-- Info-ZIP's extended timestamp: the time as a signed 32-bit number.
local function timestamp_extra(mtime)
  mtime = math.max(-2 ^ 31, math.min(2 ^ 31 - 1, mtime))
  if mtime < 0 then mtime = mtime + 2 ^ 32 end
  return bytes(0x5455, 2) .. bytes(5, 2) .. "\1" .. bytes(mtime, 4)
end

--- A writer of zip entries, from [`writer`]: one `add` call for each entry.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("hello.txt", "Hello\n"))
--- local bytes = assert(z:finish())
--- ```
---
--- # Notes
---
--- - An entry name can be added once: a second `add` of the name raises.
---@class std.archive.zip.writer
---@field package out std.archive.output
---@field package written integer
---@field package records table[]
---@field package names table<string, boolean>
---@field package level integer?
---@field package _zip64 boolean? (tests: zip64 records whatever the sizes)
local Writer = {}
Writer.__index = Writer

local function put(self, data)
  self.written = self.written + #data
  return self.out:put(data)
end

local function writer_fail(self, message, code)
  self.out:abort()
  self.out.failure = { message, code }
  return nil, message, code
end

local function check_open(self, func)
  if getmetatable(self) ~= Writer then error(("archive.zip: writer:%s: not a writer"):format(func), 3) end
  if self.out.done then error(("archive.zip: writer:%s: the writer is finished"):format(func), 3) end
end

local function mode_of(mode, default, func)
  if mode == nil then return default end
  if type(mode) == "string" and mode:match("^[0-7][0-7][0-7][0-7]?$") then return tonumber(mode, 8) end
  if type(mode) == "number" and mode >= 0 and mode <= 4095 and mode % 1 == 0 then return mode end
  bad(func, ("mode: an octal string such as \"644\" expected, got %s"):format(tostring(mode)), 3)
end

local function mtime_of(mtime, func)
  if mtime == nil then return os.time() end
  if type(mtime) ~= "number" or mtime ~= mtime or mtime == math.huge or mtime == -math.huge then
    bad(func, "mtime: a number of seconds expected, got " .. tostring(mtime), 3)
  end
  return math.floor(mtime)
end

-- Whether `s` is UTF-8 as decoders check it (no overlong forms,
-- surrogates or code points past U+10FFFF): Python refuses a whole
-- archive whose flagged name is not.
local function utf8_valid(s)
  local i, n = 1, #s
  while i <= n do
    local c = s:byte(i)
    local len, lo, hi = 1, 0x80, 0xBF
    if c < 0x80 then
      len = 1
    elseif c >= 0xC2 and c <= 0xDF then
      len = 2
    elseif c >= 0xE0 and c <= 0xEF then
      len = 3
      if c == 0xE0 then lo = 0xA0 elseif c == 0xED then hi = 0x9F end
    elseif c >= 0xF0 and c <= 0xF4 then
      len = 4
      if c == 0xF0 then lo = 0x90 elseif c == 0xF4 then hi = 0x8F end
    else
      return false
    end
    if i + len - 1 > n then return false end
    for j = i + 1, i + len - 1 do
      local b = s:byte(j)
      if j == i + 1 then
        if b < lo or b > hi then return false end
      elseif b < 0x80 or b > 0xBF then
        return false
      end
    end
    i = i + len
  end
  return true
end

-- Starts an entry: its record and local header. `known` holds crc, csize
-- and usize when the data is known before it is written.
local function begin(self, name, method, attr, mtime, known)
  local r = { name = name, method = method, attr = attr, mtime = mtime, offset = self.written }
  r.time, r.date = dos_of(mtime)
  r.flags = name:find("[\128-\255]") and utf8_valid(name) and 2048 or 0
  local extra
  if known then
    r.crc, r.csize, r.usize = known.crc, known.csize, known.usize
    r.zip64 = self._zip64 or r.csize >= U32 or r.usize >= U32
    extra = r.zip64 and (bytes(1, 2) .. bytes(16, 2) .. bytes(r.usize, 8) .. bytes(r.csize, 8)) or ""
  else
    r.flags = r.flags + 8 -- a data descriptor follows
    r.crc, r.csize, r.usize = 0, 0, 0
    r.zip64 = true -- sizes unknown: room for any
    extra = bytes(1, 2) .. bytes(16, 2) .. bytes(0, 8) .. bytes(0, 8)
  end
  extra = extra .. timestamp_extra(mtime)
  local csize, usize = r.csize, r.usize
  if r.zip64 then csize, usize = U32, U32 end -- (in the zip64 field, or the descriptor)
  local head = "PK\3\4" .. bytes(r.zip64 and 45 or 20, 2) .. bytes(r.flags, 2) .. bytes(method, 2)
    .. bytes(r.time, 2) .. bytes(r.date, 2) .. bytes(r.crc, 4) .. bytes(csize, 4) .. bytes(usize, 4)
    .. bytes(#name, 2) .. bytes(#extra, 2) .. name .. extra
  self.records[#self.records + 1] = r
  local ok, message, code = put(self, head)
  if not ok then return nil, message, code end
  return true, r
end

local function check_new(self, name, func)
  if self.names[name] then error(("archive.zip: writer:%s: %q twice"):format(func, name), 3) end
  self.names[name] = true
end

-- Adds an entry whose data is a string: deflated, or stored when deflate
-- does not make it smaller.
local function add_string(self, name, data, attr, mtime, store)
  local method, packed = 0, data
  if not store and #data > 0 then
    local deflated = deflate.compress(data, { level = self.level })
    if #deflated < #data then method, packed = 8, deflated end
  end
  local ok, message, code = begin(self, name, method, attr, mtime,
    { crc = hash.crc32(data), csize = #packed, usize = #data })
  if not ok then return nil, message, code end
  return put(self, packed)
end

-- Adds an entry whose data comes from a stream: deflated a piece at a
-- time, its CRC and sizes in a data descriptor.
local function add_stream(self, name, stream, attr, mtime, size)
  local ok, r, message, code
  ok, r, code = begin(self, name, 8, attr, mtime, nil)
  if not ok then return nil, r, code end
  local enc = deflate.compressor({ level = self.level })
  local crc, usize, csize = 0, 0, 0
  while true do
    local piece
    piece, message, code = stream:read(source.CHUNK)
    if piece == nil or piece == "" then
      if message then return writer_fail(self, message, code) end
      break
    end
    crc, usize = hash.crc32(piece, crc) --[[@as integer]], usize + #piece
    if size and usize > size then
      return writer_fail(self, ("archive.zip: %q: more data than its size"):format(name), "invalid")
    end
    local out = assert(enc:write(piece))
    csize = csize + #out
    ok, message, code = put(self, out)
    if not ok then return nil, message, code end
  end
  if size and usize ~= size then
    return writer_fail(self, ("archive.zip: %q: the data ended before its size"):format(name), "invalid")
  end
  local out = assert(enc:finish())
  csize = csize + #out
  ok, message, code = put(self, out)
  if not ok then return nil, message, code end
  r.crc, r.csize, r.usize = crc, csize, usize
  return put(self, "PK\7\8" .. bytes(crc, 4) .. bytes(csize, 8) .. bytes(usize, 8))
end

local ADD = { mode = true, mtime = true, size = true }

---The options of [`add`].
---@class std.archive.zip.add_options
---@field mode? string|integer the permissions, such as `"644"` (default `"644"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)
---@field size? integer the bytes a stream gives, when it is known

--- Adds an entry named `name` with `data`: a string, or a stream.
---
--- A string is deflated, or stored when deflate does not make it smaller. A stream
--- is deflated a piece at a time, so any size works. With `opts.size`, the size is
--- known before the data, which is then written without a data descriptor. The
--- options are `mode` (`"644"` by default) and `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("hello.txt", "Hello\n", { mode = "644", mtime = 0 }))
--- ```
---
--- A stream, with its size:
---
--- ```lua
--- local sent = false
--- local stream = { read = function(_, n)
---   if sent then return nil end
---   sent = true
---   return "Hi"
--- end }
--- local z = assert(zip.writer())
--- assert(z:add("hi.txt", stream, { size = 2 }))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the output fails, for example `no_space`, or
--- when a stream gives other than `size` bytes (`invalid`). After an error the
--- writer is abandoned.
---
--- # Raises
---
--- Raises if the writer is finished, if `name` is not a valid name, if the name was
--- added before, if `data` is neither a string nor a stream, or if an option is
--- unknown or wrong.
---@param name string the path inside the archive, relative and with `/`
---@param data string|{read: fun(self: any, n: integer): string?, string?, string?} the data, or a stream
---@param opts? std.archive.zip.add_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add(name, data, opts)
  check_open(self, "add")
  name = output.check_name(name, "archive.zip: writer:add", 2)
  opts = options(opts, ADD, "writer:add")
  local mode, mtime = mode_of(opts.mode, 420, "writer:add"), mtime_of(opts.mtime, "writer:add")
  local size = opts.size
  if size ~= nil and (type(size) ~= "number" or size < 0 or size % 1 ~= 0) then
    bad("writer:add", "size: a non-negative integer expected")
  end
  local attr = 0x8000 + mode -- S_IFREG
  if type(data) == "string" then
    check_new(self, name, "add")
    return add_string(self, name, data, attr, mtime)
  end
  if not ((type(data) == "table" or type(data) == "userdata") and data.read) then
    bad("writer:add", "data: a string or an object with read(n) expected, got " .. type(data))
  end
  check_new(self, name, "add")
  return add_stream(self, name, data, attr, mtime, size)
end

local META = { mode = true, mtime = true }

---The options of [`add_dir`].
---@class std.archive.zip.add_dir_options
---@field mode? string|integer the permissions (default `"755"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)

--- Adds a directory. Its name gets a `/`.
---
--- The options are `mode` (`"755"` by default) and `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add_dir("docs"))
--- local entry = assert(assert(zip.reader(assert(z:finish()))):find("docs/"))
--- entry.kind --> "dir"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the output fails, for example `no_space`.
---
--- # Raises
---
--- Raises if the writer is finished, if `name` is not a valid name or was added
--- before, or if an option is unknown or wrong.
---@param name string the directory's path inside the archive
---@param opts? std.archive.zip.add_dir_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_dir(name, opts)
  check_open(self, "add_dir")
  name = output.check_name(name, "archive.zip: writer:add_dir", 2) .. "/"
  opts = options(opts, META, "writer:add_dir")
  check_new(self, name, "add_dir")
  return add_string(self, name, "", 0x4000 + mode_of(opts.mode, 493, "writer:add_dir"),
    mtime_of(opts.mtime, "writer:add_dir"), true)
end

---The options of [`add_symlink`].
---@class std.archive.zip.add_symlink_options
---@field mode? string|integer the permissions (default `"777"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)

--- Adds a symbolic link named `name` that points to `target`.
---
--- The target is stored as data, as Info-ZIP does, so it is at most 4096 bytes. It
--- is not checked against the disk. The options are `mode` (`"777"` by default) and
--- `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add_symlink("latest", "releases/1.2"))
--- local entry = assert(assert(zip.reader(assert(z:finish()))):find("latest"))
--- entry.kind --> "symlink"
--- entry.link --> "releases/1.2"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the output fails, for example `no_space`.
---
--- # Raises
---
--- Raises if the writer is finished, if `name` is not a valid name or was added
--- before, if `target` is empty, has a NUL or is longer than 4096 bytes, or if an
--- option is unknown or wrong.
---@param name string the link's path inside the archive
---@param target string the path the link points to, stored as it is written
---@param opts? std.archive.zip.add_symlink_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_symlink(name, target, opts)
  check_open(self, "add_symlink")
  name = output.check_name(name, "archive.zip: writer:add_symlink", 2)
  if type(target) ~= "string" or target == "" or target:find("%z") or #target > LINK_MAX then
    bad("writer:add_symlink", "target: a non-empty string without NUL, at most 4096 bytes, expected")
  end
  opts = options(opts, META, "writer:add_symlink")
  check_new(self, name, "add_symlink")
  return add_string(self, name, target, 0xA000 + mode_of(opts.mode, 511, "writer:add_symlink"),
    mtime_of(opts.mtime, "writer:add_symlink"), true)
end

local ADD_FILE = { mode = true, mtime = true, follow = true }

---The options of [`add_file`].
---@class std.archive.zip.add_file_options
---@field mode? string|integer the permissions (default: the file's own)
---@field mtime? number the modification time, in seconds since the epoch (default: the file's own)
---@field follow? boolean stores what a link points to, instead of the link (default `false`)

--- Adds what is at `path` on disk as `name`: a file, a directory or a link.
---
--- A file keeps its data, mode and time. A directory is added as an entry only.
--- A link is added as a link, or, with `follow`, as the file or directory it
--- points to. Other kinds, such as devices, FIFOs and sockets, are `invalid`.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- assert(fs.write("README.md", "# docs\n"))
--- local z = assert(zip.writer())
--- assert(z:add_file("docs/README.md", "README.md", { mtime = 0 }))
--- local entry = assert(assert(zip.reader(assert(z:finish()))):find("docs/README.md"))
--- entry.size --> 7
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `not_found` when `path` does not exist, `invalid`
--- for a device, FIFO or socket, and the codes of the file system for a file that
--- cannot be read.
---
--- # Raises
---
--- Raises if the writer is finished, if `name` is not a valid name or was added
--- before, if `path` is not a string, or if an option is unknown or wrong.
---@param name string the name inside the archive
---@param path string the path on disk
---@param opts? std.archive.zip.add_file_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_file(name, path, opts)
  check_open(self, "add_file")
  output.check_name(name, "archive.zip: writer:add_file", 2)
  if type(path) ~= "string" then bad("writer:add_file", "path: a string expected") end
  opts = options(opts, ADD_FILE, "writer:add_file")
  local info, message, code = (opts.follow and fs.stat or fs.lstat)(path)
  if not info then return nil, message, code end
  local meta = { mode = opts.mode or info.mode, mtime = opts.mtime or info.mtime }
  if info.type == "dir" then return self:add_dir(name, meta) end
  if info.type == "link" then
    local target
    target, message, code = fs.readlink(path)
    if not target then return nil, message, code end
    return self:add_symlink(name, target, { mtime = meta.mtime })
  end
  if info.type ~= "file" then
    return nil, ("archive.zip: %q: a %s, not a file, directory or link"):format(path, info.type), "invalid"
  end
  if info.size <= WHOLE then
    local data
    data, message, code = fs.read(path)
    if not data then return nil, message, code end
    if #data ~= info.size then
      return nil, ("archive.zip: %q: %d bytes, not the %d it had"):format(path, #data, info.size), "invalid"
    end
    return self:add(name, data, meta)
  end
  local file
  file, message, code = fs.open(path, "r")
  if not file then return nil, message, code end
  meta.size = info.size
  local ok
  ok, message, code = self:add(name, file, meta)
  file:close()
  return ok, message, code
end

--- Writes the central directory and ends the archive. Returns its bytes for memory,
--- or `true` for a path or a stream.
---
--- A path's temporary file is renamed to the path now.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("hello.txt", "Hello\n"))
--- local bytes = assert(z:finish())
--- bytes:sub(1, 2) --> "PK"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the output fails, for example `no_space`.
---
--- # Raises
---
--- Raises if the writer is finished already.
---@return true|string|nil result `true` for a path or a stream, the bytes for memory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:finish()
  check_open(self, "finish")
  local start = self.written
  local central = {}
  for _, r in ipairs(self.records) do
    local z64 = {}
    local usize, csize, offset = r.usize, r.csize, r.offset
    if self._zip64 or usize >= U32 then z64[#z64 + 1], usize = bytes(usize, 8), U32 end
    if self._zip64 or csize >= U32 then z64[#z64 + 1], csize = bytes(csize, 8), U32 end
    if self._zip64 or offset >= U32 then z64[#z64 + 1], offset = bytes(offset, 8), U32 end
    local extra = ""
    if #z64 > 0 then
      local body = table.concat(z64)
      extra = bytes(1, 2) .. bytes(#body, 2) .. body
    end
    extra = extra .. timestamp_extra(r.mtime)
    local needed = #z64 > 0 and 45 or 20
    central[#central + 1] = "PK\1\2" .. bytes(0x0300 + 45, 2) .. bytes(needed, 2) .. bytes(r.flags, 2)
      .. bytes(r.method, 2) .. bytes(r.time, 2) .. bytes(r.date, 2) .. bytes(r.crc, 4) .. bytes(csize, 4)
      .. bytes(usize, 4) .. bytes(#r.name, 2) .. bytes(#extra, 2) .. bytes(0, 2) .. bytes(0, 2) .. bytes(0, 2)
      .. bytes(r.attr * 65536 + (math.floor(r.attr / 4096) == 4 and 16 or 0), 4) .. bytes(offset, 4)
      .. r.name .. extra
  end
  local cd = table.concat(central)
  local ok, message, code = put(self, cd)
  if not ok then return nil, message, code end
  local count, size, at = #self.records, #cd, start
  local tail = ""
  if self._zip64 or count >= 0xFFFF or size >= U32 or at >= U32 then
    local z64_at = self.written
    tail = "PK\6\6" .. bytes(44, 8) .. bytes(0x0300 + 45, 2) .. bytes(45, 2) .. bytes(0, 4) .. bytes(0, 4)
      .. bytes(count, 8) .. bytes(count, 8) .. bytes(size, 8) .. bytes(at, 8)
      .. "PK\6\7" .. bytes(0, 4) .. bytes(z64_at, 8) .. bytes(1, 4)
    count, size, at = math.min(count, 0xFFFF), math.min(size, U32), math.min(at, U32)
    if self._zip64 then count, size, at = 0xFFFF, U32, U32 end
  end
  tail = tail .. "PK\5\6" .. bytes(0, 2) .. bytes(0, 2) .. bytes(count, 2) .. bytes(count, 2) .. bytes(size, 4)
    .. bytes(at, 4) .. bytes(0, 2)
  ok, message, code = put(self, tail)
  if not ok then return nil, message, code end
  return self.out:finish()
end

--- Abandons the writer: a path's temporary file is removed, and nothing is written.
---
--- Closing a finished writer does nothing.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- local z = assert(zip.writer("abandoned.zip"))
--- assert(z:add("x.txt", "x"))
--- z:close()
--- fs.stat("abandoned.zip") --> nil
--- ```
function Writer:close()
  if getmetatable(self) == Writer and not self.out.done then self.out:abort() end
end

---The options of [`writer`].
---@class std.archive.zip.writer_options
---@field level? integer the deflate level, from 0 to 9 (default: 6)

--- Returns a writer of a new zip archive: to a path, to a stream, or to memory.
---
--- A path is written to a temporary file, which `finish` renames. A stream gets the
--- bytes as they are written, and the caller closes it. For memory, `finish` returns
--- the bytes. The option `level` is the deflate level, from 0 to 9.
---
--- # Examples
---
--- ```lua
--- local w = assert(zip.writer("dist.zip"))
--- assert(w:add("app.lua", "print(1)\n"))
--- assert(w:finish())
--- ```
---
--- In memory:
---
--- ```lua
--- local z = assert(zip.writer())
--- assert(z:add("report.csv", "a,b\n1,2\n"))
--- local bytes = assert(z:finish())
--- bytes:sub(1, 2) --> "PK"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the temporary file of a path cannot be made:
--- `not_found` for a missing directory, `permission` for one that cannot be written.
---
--- # Raises
---
--- Raises if `target` is not a path, a stream or nothing, if `opts` has an unknown
--- option, or if `level` is not a deflate level from 0 to 9.
---@param target? string|{write: fun(self: any, data: string): any} the path, a stream, or nothing for memory
---@param opts? std.archive.zip.writer_options
---@return std.archive.zip.writer|nil writer the writer, or nil when it cannot start
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function zip.writer(target, opts)
  if type(target) == "table" and not output.is_stream(target) and opts == nil then target, opts = nil, target end
  if target ~= nil and type(target) ~= "string" and not output.is_stream(target) then
    error(("bad argument #1 to 'archive.zip.writer' (a path, a stream or nothing expected, got %s)")
      :format(type(target)), 2)
  end
  opts = options(opts, { level = true }, "writer")
  if opts.level ~= nil then deflate.compressor({ level = opts.level }) end -- checks it (raises)
  local out, message, code = output.open(target, "archive.zip")
  if not out then return nil, message, code end
  return (setmetatable({ out = out, written = 0, records = {}, names = {}, level = opts.level }, Writer))
end

-- Extraction -------------------------------------------------------------------------

--- Extracts the zip archive at `path` into `dir`, safely, and returns a report.
---
--- The rules and the options are those of [`@std.archive`]'s `extract`: `dir` is
--- created when it is missing, an entry that would leave it is refused with
--- `unsafe`, and nothing is written through a link.
---
--- # Examples
---
--- ```lua
--- local w = assert(zip.writer("release.zip"))
--- assert(w:add("release/notes.txt", "Hello\n"))
--- assert(w:finish())
--- local report = assert(zip.extract("release.zip", "zip-out", { strip = 1 }))
--- report.entries --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `unsafe`, `exists`, `too_long`, `invalid`,
--- `truncated` or `unsupported`, as [`@std.archive`]'s `extract` does; and
--- `not_found` when `path` does not exist.
---
--- # Raises
---
--- Raises if `path` or `dir` is not a string, or if `opts` has an unknown or wrong option.
---@param path string the archive's path
---@param dir string the destination; created when it is missing
---@param opts? std.archive.extract_options
---@return std.archive.report|nil report what was extracted
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function zip.extract(path, dir, opts)
  if type(path) ~= "string" then error("bad argument #1 to 'archive.zip.extract' (string expected)", 2) end
  if type(dir) ~= "string" then error("bad argument #2 to 'archive.zip.extract' (string expected)", 2) end
  opts = extract.check(opts, "archive.zip.extract")
  local r, message, code = zip.open(path, { max = opts.max, entries = opts.entries })
  if not r then return nil, message, code end
  local report
  report, message, code = extract.extract(r, dir, opts, "archive.zip.extract")
  r:close()
  return report, message, code
end

--- Returns the entries of the zip archive at `path` as plain tables.
---
--- Each table has the fields of `std.archive.entry`: `name`, `kind`, `size`,
--- `mode`, `mtime`, and `link` for a link.
---
--- # Examples
---
--- ```lua
--- local z = assert(zip.writer("list.zip"))
--- assert(z:add("a.txt", "a"))
--- assert(z:finish())
--- local entries = assert(zip.list("list.zip"))
--- entries[1].name --> "a.txt"
--- entries[1].size --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `not_found` for a missing file, and the codes of
--- [`open`] for a file that is not a readable zip archive.
---
--- # Raises
---
--- Raises if `path` is not a string.
---@param path string the archive's path
---@param opts? std.archive.zip.open_options
---@return std.archive.entry[]|nil entries the entries, as plain tables
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function zip.list(path, opts)
  local r, message, code = zip.open(path, opts)
  if not r then return nil, message, code end
  local list
  list, message, code = extract.list(r)
  r:close()
  return list, message, code
end

return zip
