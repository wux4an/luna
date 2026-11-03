-- Reads and writes tar archives: POSIX ustar and pax, with GNU's long names
-- read. An archive is plain, gzip or zstd compressed, and it comes from a path,
-- a string or any stream.
--
-- [`reader`] and [`open`] give the entries one after the other; [`writer`]
-- writes them. [`extract`] and [`list`] handle a whole archive at once. Errors
-- are returned as `nil, message, code`: a damaged archive is `invalid` or
-- `truncated`, and a feature this module does not read is `unsupported`.
--
-- # Examples
--
-- ```lua
-- local mem = assert(tar.writer())
-- assert(mem:add("hello.txt", "Hello\n"))
-- local r = assert(tar.reader(assert(mem:finish())))
-- local entry = assert(r:next())
-- entry.name --> "hello.txt"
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

-- Developer notes: a Lua module over @std.compress (gzip, zstd), @std.fs and
-- the internal parts of @std.archive (internals/specs/std-archive.md).

local extract = require("@std.archive.internal.extract")
local output = require("@std.archive.internal.output")
local source = require("@std.archive.internal.source")
local gzip = require("@std.compress.gzip")
local zstd = require("@std.compress.zstd")
local fs = require("@std.fs")

---@class std.archive.tar
local tar = {}

local BLOCK = 512
local MAX = 1024 * 1024 * 1024
local ENTRIES = 100000
local READ_ALL = 64 * 1024 * 1024
-- A pax record set and a GNU long name are held whole: at most this much.
local PAX_MAX = 1024 * 1024
local NAME_MAX = 64 * 1024

local ZERO = ("\0"):rep(BLOCK)

local function bad(func, message, level)
  error(("bad argument to 'archive.tar.%s' (%s)"):format(func, message), (level or 2) + 1)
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

local function mode_string(mode) return ("%03o"):format(mode % 4096) end

-- Reading ----------------------------------------------------------------------------

--- An entry of an archive: a file, a directory, a link, or another kind.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("hello.txt", "Hello\n"))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
--- entry.name --> "hello.txt"
--- entry.kind --> "file"
--- entry.size --> 6
--- ```
---
--- # Notes
---
--- - Read its data with `read` or `read_all` before the reader moves on.
---@class std.archive.entry
---@field name string the path inside the archive; a directory's ends with `/`
---@field kind "file"|"dir"|"symlink"|"hardlink"|"other" what the entry is
---@field size integer the size of its data in bytes (0 but for a file)
---@field mode string the permission bits, such as `"644"`
---@field mtime integer the time in seconds since the epoch (UTC)
---@field link string? the target of a link
---@field err string? the message of a failure: set on the item that `entries` yields for it
---@field code string? the stable code of a failure
---@field package _state table
---@field package _reader std.archive.tar.reader
local Entry = {}
Entry.__index = Entry

--- A reader of tar entries, one after the other, from [`reader`] or [`open`].
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("a.txt", "a"))
--- local r = assert(tar.reader(assert(mem:finish())))
--- r:next().name --> "a.txt"
--- r:close()
--- ```
---
--- # Notes
---
--- - [`next`] moves past the data that was not read.
---@class std.archive.tar.reader
---@field package src std.archive.source
---@field package file std.fs.file?
---@field package max integer?
---@field package through integer
---@field package entries_max integer?
---@field package headers integer
---@field package current table?
---@field package global table
---@field package failure table?
---@field package finished boolean?
---@field package compressed boolean
local Reader = {}
Reader.__index = Reader

local function fail(self, message, code)
  self.failure = { ("archive.tar: %s"):format(message), code }
  return nil, self.failure[1], code
end

local function input_fail(self, message, code)
  if code == "truncated" or code == "invalid" or code == "too_long" then
    return fail(self, (message:gsub("^compress%.[%w.]+: ", "")), code)
  end
  self.failure = { message, code }
  return nil, message, code
end

-- Moves past the rest of the current entry's data and its padding.
local function leave(self)
  local cur = self.current
  if not cur then return true end
  self.current = nil
  cur.state.gone = true
  local left = cur.state.left + cur.state.padding
  while left > 0 do
    local piece, message, code = self.src:some(math.min(left, source.CHUNK))
    if not piece then
      if message then return input_fail(self, message, code) end
      return fail(self, "the data ends inside an entry", "truncated")
    end
    left = left - #piece
  end
  return true
end

-- Reads `size` bytes of a meta entry (pax records, a GNU long name) and
-- its padding, at most `max`.
local function meta_data(self, size, max, what)
  if size > max then return fail(self, ("%s of %d bytes (at most %d)"):format(what, size, max), "too_long") end
  if self.max and size > self.max - self.through then
    return fail(self, ("%s of %d bytes, past what is left of max"):format(what, size), "too_long")
  end
  self.through = self.through + size
  local data, message, code = self.src:need(size)
  if data == false then data, message, code = nil, "the data ends inside an entry", "truncated" end
  if not data then return input_fail(self, message, code) end
  local padding = (BLOCK - size % BLOCK) % BLOCK
  if padding > 0 then
    local pad, m, c = self.src:need(padding)
    if pad == false then pad, m, c = nil, "the data ends inside an entry", "truncated" end
    if not pad then return input_fail(self, m, c) end
  end
  return data
end

-- pax records: "<length> <key>=<value>\n", the length covering the whole
-- record. A table of them, or nil, message.
local function pax_records(data)
  local records, at = {}, 1
  while at <= #data do
    local digits = data:match("^(%d+) ", at)
    if not digits or #digits > 9 then return nil, "a malformed pax record" end
    local length = source.decimal(digits)
    if not length or length < #digits + 4 or at + length - 1 > #data then return nil, "a malformed pax record" end
    local record = data:sub(at + #digits + 1, at + length - 1)
    if record:sub(-1) ~= "\n" then return nil, "a malformed pax record" end
    local key, value = record:match("^([^=]+)=(.*)\n$")
    if not key then return nil, "a malformed pax record" end
    records[key] = value
    at = at + length
  end
  return records
end

-- The fields a pax record set gives an entry. A table, or nil, message, code.
local function pax_fields(records, global)
  local fields = {}
  for key, value in pairs(records) do
    if key:find("^GNU%.sparse%.") then return nil, "a GNU sparse file", "unsupported" end
    if key == "mtime" then
      local n, message, code = source.decimal(value, true, true)
      if not n then return nil, "pax mtime: " .. message, code end
      fields.mtime = n
    elseif not global then
      if key == "size" then
        local n, message, code = source.decimal(value)
        if not n then return nil, "pax size: " .. message, code end
        fields.size = n
      elseif key == "path" then
        if value == "" or #value > NAME_MAX or value:find("%z") then return nil, "a malformed pax path", "invalid" end
        fields.path = value
      elseif key == "linkpath" then
        if #value > NAME_MAX or value:find("%z") then return nil, "a malformed pax linkpath", "invalid" end
        fields.linkpath = value
      end
    end
  end
  return fields
end

local function cstring(field) return (field:match("^[^%z]*")) end

local KINDS = {
  ["0"] = "file",
  ["\0"] = "file",
  ["7"] = "file",
  ["1"] = "hardlink",
  ["2"] = "symlink",
  ["5"] = "dir",
  ["D"] = "dir",
  ["3"] = "other",
  ["4"] = "other",
  ["6"] = "other",
}

-- The header's checksum: the sum of its bytes with the checksum field as
-- spaces, unsigned or (old tars) signed.
local function checksum_ok(block)
  local stored = source.octal(block:sub(149, 156))
  if not stored then return false end
  local unsigned, signed = 0, 0
  for i = 1, BLOCK do
    local b = (i >= 149 and i <= 156) and 32 or block:byte(i)
    unsigned = unsigned + b
    signed = signed + (b >= 128 and b - 256 or b)
  end
  return stored == unsigned or stored == signed
end

--- Returns the next entry, or `nil` at the end of the archive.
---
--- Read the data of an entry, with `read` or `read_all`, before the next call:
--- the reader moves past what is not read. A directory's name ends with `/`,
--- and a link has its target in `link`.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("a.txt", "a"))
--- assert(mem:add("b.txt", "bb"))
--- local r = assert(tar.reader(assert(mem:finish())))
--- r:next().name --> "a.txt"
--- r:next().size --> 2
--- r:next() --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the archive is damaged:
---
--- - `invalid`: a header has a wrong checksum, a size is negative, an entry has
---   no name, or extended headers have no entry after them.
--- - `truncated`: the data ends before the end of the archive, or inside an entry.
--- - `too_long`: an entry or a header is past `max`, or there are more headers
---   than `entries`.
--- - `unsupported`: a sparse file, a multi-volume entry, or bzip2 or xz compression.
---
--- ```lua
--- local r = assert(tar.reader(("x"):rep(600)))
--- local entry, message, code = r:next()
--- code --> "invalid"
--- ```
---@return std.archive.entry|nil entry the next entry, or nil at the end
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Reader:next()
  if self.failure then return nil, self.failure[1], self.failure[2] end
  if self.finished then return nil end
  local ok, message, code = leave(self)
  if not ok then return nil, message, code end
  local pending = {} -- pax x fields and GNU long names for the next entry
  local meta = false
  while true do
    self.headers = self.headers + 1
    if self.entries_max and self.headers > self.entries_max then
      return fail(self, ("more than %d headers"):format(self.entries_max), "too_long")
    end
    local block
    block, message, code = self.src:need(BLOCK)
    if block == false then return fail(self, "the data ends before the end of the archive", "truncated") end
    if not block then return input_fail(self, message, code) end
    if block == ZERO then
      if meta then return fail(self, "extended headers with no entry after them", "invalid") end
      self.finished = true
      if self.compressed then
        ok, message, code = self.src:drain(self.max and self.max - self.through)
        if not ok then return input_fail(self, message, code) end
      end
      return nil
    end
    if not checksum_ok(block) then return fail(self, "a header with a wrong checksum", "invalid") end
    local size
    size, message, code = source.octal(block:sub(125, 136))
    if not size then return fail(self, "size: " .. message, code) end
    if size < 0 then return fail(self, "a negative size", "invalid") end
    local type = block:sub(157, 157)
    if type == "x" or type == "g" then
      local data
      data, message, code = meta_data(self, size, PAX_MAX, "a pax record set")
      if not data then return nil, message, code end
      local records
      records, message = pax_records(data)
      if not records then return fail(self, message, "invalid") end
      local fields
      fields, message, code = pax_fields(records, type == "g")
      if not fields then return fail(self, message, code) end
      for k, v in pairs(fields) do
        if type == "g" then self.global[k] = v else pending[k] = v end
      end
      meta = true
    elseif type == "L" or type == "K" then
      local data
      data, message, code = meta_data(self, size, NAME_MAX, "a GNU long name")
      if not data then return nil, message, code end
      data = cstring(data)
      if type == "L" then pending.long_name = data else pending.long_link = data end
      meta = true
    elseif type == "S" or type == "M" or type == "N" then
      return fail(self, ("a GNU %s entry"):format(type == "S" and "sparse" or "multi-volume"), "unsupported")
    else
      local mode, mtime
      mode, message, code = source.octal(block:sub(101, 108))
      if not mode then return fail(self, "mode: " .. message, code) end
      mtime, message, code = source.octal(block:sub(137, 148))
      if not mtime then return fail(self, "mtime: " .. message, code) end
      local magic, version = block:sub(258, 263), block:sub(264, 265)
      local name = cstring(block:sub(1, 100))
      if magic == "ustar\0" and version == "00" then
        local prefix = cstring(block:sub(346, 500))
        if prefix ~= "" then name = prefix .. "/" .. name end
      end
      name = pending.path or pending.long_name or name
      local link = pending.linkpath or pending.long_link or cstring(block:sub(158, 257))
      size = pending.size or size
      mtime = pending.mtime or self.global.mtime or mtime
      local kind = KINDS[type] or "file"
      if (type == "0" or type == "\0") and name:sub(-1) == "/" then kind = "dir" end
      if kind == "dir" and name:sub(-1) ~= "/" then name = name .. "/" end
      if name == "" then return fail(self, "an entry with no name", "invalid") end
      if self.max and size > self.max - self.through then
        return fail(self, ("an entry of %d bytes, past what is left of max"):format(size), "too_long")
      end
      self.through = self.through + size
      local state = { left = size, padding = (BLOCK - size % BLOCK) % BLOCK }
      if type == "V" then
        self.current = { state = state }
        ok, message, code = leave(self)
        if not ok then return nil, message, code end
        pending, meta = {}, false
      else
        local entry = setmetatable({
          name = name,
          kind = kind,
          size = kind == "file" and size or 0,
          mode = mode_string(mode),
          mtime = math.floor(mtime),
          link = (kind == "symlink" or kind == "hardlink") and link or nil,
          _state = state,
          _reader = self,
        }, Entry)
        self.current = { state = state }
        return entry
      end
    end
  end
end

--- Returns an iterator over the entries; a failure is its last item.
---
--- Each call of the iterator gives an entry. A failure is given as an entry
--- with `err` and `code` set, and then the iteration ends.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("a.txt", "a"))
--- assert(mem:add("b.txt", "bb"))
--- local names = {}
--- for entry in assert(tar.reader(assert(mem:finish()))):entries() do
---   names[#names + 1] = entry.name
--- end
--- names --> {"a.txt", "b.txt"}
--- ```
---
--- # Notes
---
--- - In a task that reads a stream, use [`next`]: a `for` loop cannot wait
---   inside a task.
---@return fun(): std.archive.entry? iterator the next entry, or nil at the end
function Reader:entries()
  local done = false
  return function()
    if done then return nil end
    local entry, message, code = self:next()
    if entry then return entry end
    done = true
    if message then return { err = message, code = code } end
    return nil
  end
end

--- Closes the file that [`open`] opened. A reader of [`reader`] has no file of
--- its own, so this does nothing for it.
---
--- Closing a reader twice does nothing.
---
--- # Examples
---
--- ```lua
--- local w = assert(tar.writer("close.tar"))
--- assert(w:add("x.txt", "x"))
--- assert(w:finish())
--- local r = assert(tar.open("close.tar"))
--- r:next().name --> "x.txt"
--- r:close()
--- ```
function Reader:close()
  if self.file then
    self.file:close()
    self.file = nil
  end
end

local function check_entry(self, func)
  local state = rawget(self, "_state")
  if not state then error(("archive.tar: entry:%s: not an entry of a reader"):format(func), 3) end
  if state.gone then error(("archive.tar: entry:%s: the reader moved past this entry"):format(func), 3) end
  return state
end

--- Returns up to `n` bytes of the entry's data, or `nil` at its end.
---
--- Only the current entry can be read. Once the reader has moved on, a read of
--- the entry raises.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("a.txt", "Hello\n"))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
--- entry:read(3) --> "Hel"
--- entry:read(100) --> "lo\n"
--- entry:read(1) --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the archive is damaged, with the codes of
--- [`next`]. Data that ends early is `truncated`.
---
--- # Raises
---
--- Raises if `n` is not a positive integer, or if the reader moved past this entry.
---@param n integer the most bytes to return
---@return string? data the data, or nil at the end of the entry
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Entry:read(n)
  local state = check_entry(self, "read")
  if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then error("archive.tar: entry:read: a positive size expected", 2) end
  local reader = self._reader
  if reader.failure then return nil, reader.failure[1], reader.failure[2] end
  if self.kind ~= "file" or state.left == 0 then return nil end
  local piece, message, code = reader.src:some(math.min(n, state.left, source.CHUNK))
  if not piece then
    if message then return input_fail(reader, message, code) end
    return fail(reader, "the data ends inside an entry", "truncated")
  end
  state.left = state.left - #piece
  return piece
end

---The options of [`read_all`].
---@class std.archive.tar.read_all_options
---@field max? integer|false the most bytes to read; `false` for no limit (default 64 MiB)

--- Returns the whole data of the entry, at most `opts.max` bytes.
---
--- The default limit is 64 MiB. An entry bigger than the limit is `too_long`
--- before any of its data is read. `max = false` removes the limit.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("a.txt", "Hello\n"))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
--- entry:read_all() --> "Hello\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `too_long` for an entry bigger than the limit,
--- and the codes of [`next`] for damaged data.
---
--- # Raises
---
--- Raises if the reader moved past this entry, or if `opts` is not a table with
--- a valid `max`.
---@param opts? std.archive.tar.read_all_options
---@return string? data the whole data
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Entry:read_all(opts)
  check_entry(self, "read_all")
  opts = options(opts, { max = true }, "entry:read_all")
  local max = limit_of(opts, "max", READ_ALL, "entry:read_all")
  if max and self.size > max then
    return nil, ("archive.tar: %q: %d bytes, more than %d"):format(self.name, self.size, max), "too_long"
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

local READER = { compression = true, max = true, entries = true }
local COMPRESSIONS = { gzip = gzip, zstd = zstd, none = true }

local function new_reader(src, file, opts, func)
  opts = options(opts, READER, func)
  local compression = opts.compression
  if compression ~= nil and not COMPRESSIONS[compression] then
    bad(func, ("compression: \"gzip\", \"zstd\" or \"none\" expected, got %s"):format(tostring(compression)), 2)
  end
  local self = setmetatable({
    src = src,
    file = file,
    max = limit_of(opts, "max", MAX, func),
    entries_max = limit_of(opts, "entries", ENTRIES, func),
    through = 0,
    headers = 0,
    global = {},
    compressed = false,
  }, Reader)
  if compression == nil then
    local head, message, code = src:need(6)
    if head == nil and code ~= "truncated" then
      self.failure = { message, code }
      return self
    end
    head = head or ""
    src.pos = 1 -- need consumed it: give it back (the buffer still holds it)
    if head:sub(1, 2) == "\31\139" then
      compression = "gzip"
    elseif head:sub(1, 4) == "\40\181\47\253" then
      compression = "zstd"
    elseif head:sub(1, 3) == "BZh" then
      fail(self, "bzip2 compression", "unsupported")
    elseif head:sub(1, 6) == "\253" .. "7zXZ\0" then
      fail(self, "xz compression", "unsupported")
    end
  end
  if compression == "gzip" or compression == "zstd" then
    local raw = src
    self.src = source.new(source.decompressing(function()
      local piece, message, code = raw:some(source.CHUNK)
      return piece, message, code
    end, COMPRESSIONS[compression] --[[@as std.compress.format]]))
    self.compressed = true
  end
  return self
end

---The options of [`reader`].
---@class std.archive.tar.reader_options
---@field compression? "gzip"|"zstd"|"none" the compression, instead of the one the first bytes give (default: found from the bytes)
---@field max? integer|false the most bytes it reads; `false` for no limit (default 1 GiB)
---@field entries? integer|false the most headers it reads; `false` for no limit (default 100 000)

--- Returns a reader of tar `data`: an archive's bytes, or a stream.
---
--- A stream is any object whose `read(n)` gives the next text, and `nil` at the
--- end. It is read as it comes, and the caller closes it. Gzip and zstd
--- compression are found from the first bytes, unless `opts.compression` says
--- `"none"`, `"gzip"` or `"zstd"`.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer(nil, { compression = "gzip" }))
--- assert(mem:add("hello.txt", "Hello\n"))
--- local r = tar.reader(assert(mem:finish()))
--- r:next().name --> "hello.txt"
--- ```
---
--- # Raises
---
--- Raises if `data` is neither a string nor an object with `read`.
---
--- # Notes
---
--- - This call does not fail on a damaged archive: [`next`] gives the error.
--- - A reader reads at most 1 GiB of data and 100 000 headers, unless `opts.max`
---   or `opts.entries` says otherwise.
---@param data string|{read: fun(self: any, n: integer): string?, string?, string?} the archive's bytes, or a stream
---@param opts? std.archive.tar.reader_options
---@return std.archive.tar.reader reader the reader
function tar.reader(data, opts)
  local src
  if type(data) == "string" then
    src = source.of_string(data)
  elseif (type(data) == "table" or type(data) == "userdata") and data.read then
    src = source.new(source.reading(data))
  else
    error(("bad argument #1 to 'archive.tar.reader' (string or stream expected, got %s)"):format(type(data)), 2)
  end
  return new_reader(src, nil, opts, "reader")
end

--- Returns a reader of the tar archive at `path`, or `nil, message, code`.
---
--- The file is opened now. The reader's `close` closes it. Compression and
--- limits are those of [`reader`].
---
--- # Examples
---
--- ```lua
--- local w = assert(tar.writer("notes.tar"))
--- assert(w:add("notes.txt", "Hello\n"))
--- assert(w:finish())
--- local r = assert(tar.open("notes.tar"))
--- r:next().name --> "notes.txt"
--- r:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the file cannot be opened: `not_found` for a
--- missing file, and `permission` for one that cannot be read, as [`@std.fs`]
--- gives them.
---
--- # Raises
---
--- Raises if `path` is not a string.
---@param path string the archive's path
---@param opts? std.archive.tar.reader_options|std.archive.tar.open_options
---@return std.archive.tar.reader|nil reader the reader, or nil when the file cannot be opened
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function tar.open(path, opts)
  if type(path) ~= "string" then
    error(("bad argument #1 to 'archive.tar.open' (string expected, got %s)"):format(type(path)), 2)
  end
  local file, message, code = fs.open(path, "r")
  if not file then return nil, message, code end
  return new_reader(source.new(source.reading(file)), file, opts, "open")
end

-- Writing ----------------------------------------------------------------------------

-- The largest value an octal field of 12 bytes holds (11 digits).
local OCTAL_MAX = 8 ^ 11 - 1
-- tar's record: an archive's length is a multiple of it.
local RECORD = 10240

local function octal(value, width)
  return ("%0" .. (width - 1) .. "o"):format(value) .. "\0"
end

local function field(text, width) return text .. ("\0"):rep(width - #text) end

-- A ustar header block.
local function header_block(name, prefix, type, size, mode, mtime, link)
  local function block(sum)
    return field(name, 100) .. octal(mode, 8) .. octal(0, 8) .. octal(0, 8) .. octal(size, 12)
      .. octal(mtime, 12) .. sum .. type .. field(link, 100) .. "ustar\0" .. "00" .. field("", 32)
      .. field("", 32) .. octal(0, 8) .. octal(0, 8) .. field(prefix, 155) .. field("", 12)
  end
  local sum, draft = 0, block("        ")
  for i = 1, BLOCK do sum = sum + draft:byte(i) end
  return block(("%06o\0 "):format(sum))
end

-- `name` as ustar's prefix and name, or nil when it does not fit.
local function split_name(name)
  if #name <= 100 then return name, "" end
  local at = 0
  while true do
    at = name:find("/", at + 1, true)
    if not at or at > 156 then return nil end
    if #name - at <= 100 and at < #name then return name:sub(at + 1), name:sub(1, at - 1) end
  end
end

-- pax records, sorted by key: "<length> <key>=<value>\n".
local function pax_data(records)
  local keys = {}
  for k in pairs(records) do keys[#keys + 1] = k end
  table.sort(keys)
  local out = {}
  for _, k in ipairs(keys) do
    local line = " " .. k .. "=" .. records[k] .. "\n"
    local n = #line + 1
    while #tostring(n) + #line ~= n do n = #tostring(n) + #line end
    out[#out + 1] = n .. line
  end
  return table.concat(out)
end

local function padding(size) return ("\0"):rep((BLOCK - size % BLOCK) % BLOCK) end

--- A writer of tar entries, from [`writer`]: one `add` call for each entry.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("hello.txt", "Hello\n"))
--- local bytes = assert(mem:finish())
--- ```
---@class std.archive.tar.writer
---@field package out std.archive.output
---@field package written integer
local Writer = {}
Writer.__index = Writer

local function put(self, data)
  self.written = self.written + #data
  return self.out:put(data)
end

local function check_open(self, func)
  if getmetatable(self) ~= Writer then error(("archive.tar: writer:%s: not a writer"):format(func), 3) end
  if self.out.done then error(("archive.tar: writer:%s: the writer is finished"):format(func), 3) end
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

-- Writes the header(s) of an entry: pax records for what ustar cannot hold.
local function write_header(self, name, type, size, mode, mtime, link)
  local records = {}
  local short, prefix = split_name(name)
  if not short then
    records.path = name
    short, prefix = name:sub(1, 100), ""
  end
  if #link > 100 then
    records.linkpath = link
    link = link:sub(1, 100)
  end
  local size_field = size
  if size > OCTAL_MAX then
    records.size = ("%d"):format(size)
    size_field = 0
  end
  local mtime_field = mtime
  if mtime < 0 or mtime > OCTAL_MAX then
    records.mtime = ("%d"):format(mtime)
    mtime_field = mtime < 0 and 0 or OCTAL_MAX
  end
  if next(records) then
    local data = pax_data(records)
    local base = name:gsub("/$", ""):match("[^/]*$")
    local ok, message, code = put(self, header_block(("PaxHeaders/" .. base):sub(1, 100), "", "x", #data,
      420, mtime_field, "") .. data .. padding(#data))
    if not ok then return nil, message, code end
  end
  return put(self, header_block(short, prefix, type, size_field, mode, mtime_field, link))
end

local function writer_fail(self, message, code)
  self.out:abort()
  self.out.failure = { message, code }
  return nil, message, code
end

-- Copies exactly `size` bytes of `stream` into the archive.
local function copy(self, stream, size, name)
  local left = size
  while left > 0 do
    local piece, message, code = stream:read(math.min(left, source.CHUNK))
    if piece == nil or piece == "" then
      if message then return writer_fail(self, message, code) end
      return writer_fail(self, ("archive.tar: %q: the data ended %d bytes before its size"):format(name, left),
        "invalid")
    end
    if #piece > left then
      return writer_fail(self, ("archive.tar: %q: more data than its size"):format(name), "invalid")
    end
    left = left - #piece
    local ok
    ok, message, code = put(self, piece)
    if not ok then return nil, message, code end
  end
  local more = stream:read(1)
  if more ~= nil and more ~= "" then
    return writer_fail(self, ("archive.tar: %q: more data than its size"):format(name), "invalid")
  end
  return put(self, padding(size))
end

local ADD = { mode = true, mtime = true, size = true }

---The options of [`add`].
---@class std.archive.tar.add_options
---@field mode? string|integer the permissions, such as `"644"` (default `"644"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)
---@field size? integer the bytes a stream gives; required for a stream

--- Adds a file named `name` with `data`: a string, or a stream of `opts.size` bytes.
---
--- A tar header comes before the data, so a stream needs its `size`. The
--- options are `mode` (`"644"` by default) and `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("hello.txt", "Hello\n", { mode = "644", mtime = 0 }))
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
--- local mem = assert(tar.writer())
--- assert(mem:add("hi.txt", stream, { size = 2 }))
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
--- Raises if the writer is finished, if `name` is not a valid name (absolute, a
--- `..` component, or a NUL), if `data` is neither a string nor a stream, if a
--- stream has no `size`, or if an option is unknown or wrong.
---@param name string the path inside the archive, relative and with `/`
---@param data string|{read: fun(self: any, n: integer): string?, string?, string?} the data, or a stream
---@param opts? std.archive.tar.add_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add(name, data, opts)
  check_open(self, "add")
  name = output.check_name(name, "archive.tar: writer:add", 2)
  opts = options(opts, ADD, "writer:add")
  local mode, mtime = mode_of(opts.mode, 420, "writer:add"), mtime_of(opts.mtime, "writer:add")
  if type(data) == "string" then
    local ok, message, code = write_header(self, name, "0", #data, mode, mtime, "")
    if not ok then return nil, message, code end
    ok, message, code = put(self, data)
    if not ok then return nil, message, code end
    return put(self, padding(#data))
  end
  if not output.is_stream(data) and not ((type(data) == "table" or type(data) == "userdata") and data.read) then
    bad("writer:add", "data: a string or an object with read(n) expected, got " .. type(data))
  end
  local size = opts.size
  if type(size) ~= "number" or size < 0 or size % 1 ~= 0 then
    bad("writer:add", "size: a reader needs its size (a tar header comes before the data)")
  end
  local ok, message, code = write_header(self, name, "0", size, mode, mtime, "")
  if not ok then return nil, message, code end
  return copy(self, data, size, name)
end

local META = { mode = true, mtime = true }

---The options of [`add_dir`].
---@class std.archive.tar.add_dir_options
---@field mode? string|integer the permissions (default `"755"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)

--- Adds a directory. Its name gets a `/`.
---
--- The options are `mode` (`"755"` by default) and `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add_dir("docs"))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
--- entry.name --> "docs/"
--- entry.kind --> "dir"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the output fails, for example `no_space`.
---
--- # Raises
---
--- Raises if the writer is finished, if `name` is not a valid name, or if an option
--- is unknown or wrong.
---@param name string the directory's path inside the archive
---@param opts? std.archive.tar.add_dir_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_dir(name, opts)
  check_open(self, "add_dir")
  name = output.check_name(name, "archive.tar: writer:add_dir", 2)
  opts = options(opts, META, "writer:add_dir")
  return write_header(self, name .. "/", "5", 0, mode_of(opts.mode, 493, "writer:add_dir"),
    mtime_of(opts.mtime, "writer:add_dir"), "")
end

---The options of [`add_symlink`].
---@class std.archive.tar.add_symlink_options
---@field mode? string|integer the permissions (default `"777"`)
---@field mtime? number the modification time, in seconds since the epoch (default: now)

--- Adds a symbolic link named `name` that points to `target`.
---
--- The target is stored as it is written: it is not checked against the disk.
--- The options are `mode` (`"777"` by default) and `mtime` (now by default).
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add_symlink("latest", "releases/1.2"))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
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
--- Raises if the writer is finished, if `name` is not a valid name, if `target` is
--- empty or has a NUL, or if an option is unknown or wrong.
---@param name string the link's path inside the archive
---@param target string the path the link points to, stored as it is written
---@param opts? std.archive.tar.add_symlink_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_symlink(name, target, opts)
  check_open(self, "add_symlink")
  name = output.check_name(name, "archive.tar: writer:add_symlink", 2)
  if type(target) ~= "string" or target == "" or target:find("%z") then
    bad("writer:add_symlink", "target: a non-empty string without NUL expected")
  end
  opts = options(opts, META, "writer:add_symlink")
  return write_header(self, name, "2", 0, mode_of(opts.mode, 511, "writer:add_symlink"),
    mtime_of(opts.mtime, "writer:add_symlink"), target)
end

local ADD_FILE = { mode = true, mtime = true, follow = true }

---The options of [`add_file`].
---@class std.archive.tar.add_file_options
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
--- local mem = assert(tar.writer())
--- assert(mem:add_file("docs/README.md", "README.md", { mtime = 0 }))
--- local entry = assert(tar.reader(assert(mem:finish())):next())
--- entry.name --> "docs/README.md"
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
--- Raises if the writer is finished, if `name` is not a valid name, if `path` is
--- not a string, or if an option is unknown or wrong.
---@param name string the name inside the archive
---@param path string the path on disk
---@param opts? std.archive.tar.add_file_options
---@return true|nil done true when the entry is added
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Writer:add_file(name, path, opts)
  check_open(self, "add_file")
  output.check_name(name, "archive.tar: writer:add_file", 2)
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
    return nil, ("archive.tar: %q: a %s, not a file, directory or link"):format(path, info.type), "invalid"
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

--- Ends the archive, and returns its bytes for memory, or `true` for a path or a stream.
---
--- The end is two zero blocks, padded to 10240 bytes as POSIX asks. A path's
--- temporary file is renamed to the path now.
---
--- # Examples
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("hello.txt", "Hello\n"))
--- local bytes = assert(mem:finish())
--- #bytes % 10240 --> 0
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
  local ending = ("\0"):rep(2 * BLOCK)
  local total = self.written + #ending
  local ok, message, code = put(self, ending .. ("\0"):rep((RECORD - total % RECORD) % RECORD))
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
--- local w = assert(tar.writer("abandoned.tar"))
--- assert(w:add("x.txt", "x"))
--- w:close()
--- fs.stat("abandoned.tar") --> nil
--- ```
function Writer:close()
  if getmetatable(self) == Writer and not self.out.done then self.out:abort() end
end

local WRITER = { compression = true, level = true }

local function compression_of(target)
  if type(target) ~= "string" then return "none" end
  if target:find("%.tar%.gz$") or target:find("%.tgz$") then return "gzip" end
  if target:find("%.tar%.zst$") or target:find("%.tzst$") then return "zstd" end
  return "none"
end

---The options of [`writer`].
---@class std.archive.tar.writer_options
---@field compression? "gzip"|"zstd"|"none" the compression (default: from the extension of the path; `"none"` for a stream or memory)
---@field level? integer the compression level (default: the format's own)

--- Returns a writer of a new tar archive: to a path, to a stream, or to memory.
---
--- A path is written to a temporary file, which `finish` renames. The
--- compression comes from the extension (`.tar.gz`, `.tgz`, `.tar.zst`, `.tzst`)
--- unless `opts.compression` says `"none"`, `"gzip"` or `"zstd"`. A stream gets
--- the bytes as they are written, and the caller closes it. For memory, `finish`
--- returns the bytes.
---
--- # Examples
---
--- ```lua
--- local w = assert(tar.writer("site.tar.gz"))
--- assert(w:add("index.html", "<h1>Hi</h1>\n"))
--- assert(w:finish())
--- ```
---
--- In memory, without compression:
---
--- ```lua
--- local mem = assert(tar.writer())
--- assert(mem:add("hello.txt", "Hello\n"))
--- local bytes = assert(mem:finish())
--- bytes:sub(258, 262) --> "ustar"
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
--- option, or if `compression` is not known.
---@param target? string|{write: fun(self: any, data: string): any} the path, a stream, or nothing for memory
---@param opts? std.archive.tar.writer_options
---@return std.archive.tar.writer|nil writer the writer, or nil when it cannot start
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function tar.writer(target, opts)
  if type(target) == "table" and not output.is_stream(target) and opts == nil then target, opts = nil, target end
  if target ~= nil and type(target) ~= "string" and not output.is_stream(target) then
    error(("bad argument #1 to 'archive.tar.writer' (a path, a stream or nothing expected, got %s)")
      :format(type(target)), 2)
  end
  opts = options(opts, WRITER, "writer")
  local compression = opts.compression or compression_of(target)
  if not COMPRESSIONS[compression] then
    bad("writer", ("compression: \"gzip\", \"zstd\" or \"none\" expected, got %s"):format(tostring(compression)))
  end
  local out, message, code = output.open(target, "archive.tar")
  if not out then return nil, message, code end
  if compression ~= "none" then out:compress(COMPRESSIONS[compression], opts.level) end
  return (setmetatable({ out = out, written = 0 }, Writer))
end

-- Extraction -------------------------------------------------------------------------

--- Extracts the tar archive at `path` into `dir`, safely, and returns a report.
---
--- The rules and the options are those of [`@std.archive`]'s `extract`: `dir` is
--- created when it is missing, an entry that would leave it is refused with
--- `unsafe`, and nothing is written through a link.
---
--- # Examples
---
--- ```lua
--- local w = assert(tar.writer("release.tar"))
--- assert(w:add("release/notes.txt", "Hello\n"))
--- assert(w:finish())
--- local report = assert(tar.extract("release.tar", "tar-out", { strip = 1 }))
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
function tar.extract(path, dir, opts)
  if type(path) ~= "string" then error("bad argument #1 to 'archive.tar.extract' (string expected)", 2) end
  if type(dir) ~= "string" then error("bad argument #2 to 'archive.tar.extract' (string expected)", 2) end
  opts = extract.check(opts, "archive.tar.extract")
  local r, message, code = tar.open(path, { max = opts.max, entries = opts.entries })
  if not r then return nil, message, code end
  local report
  report, message, code = extract.extract(r, dir, opts, "archive.tar.extract")
  r:close()
  return report, message, code
end

---The options of [`list`].
---@class std.archive.tar.open_options
---@field max? integer|false the most bytes it reads; `false` for no limit (default 1 GiB)
---@field entries? integer|false the most headers it reads; `false` for no limit (default 100 000)

--- Returns the entries of the tar archive at `path` as plain tables.
---
--- Each table has the fields of `std.archive.entry`: `name`, `kind`, `size`,
--- `mode`, `mtime`, and `link` for a link.
---
--- # Examples
---
--- ```lua
--- local w = assert(tar.writer("list.tar"))
--- assert(w:add("a.txt", "a"))
--- assert(w:finish())
--- local entries = assert(tar.list("list.tar"))
--- entries[1].name --> "a.txt"
--- entries[1].size --> 1
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`: `not_found` for a missing file, and the codes of
--- a damaged archive that [`next`] gives (`invalid`, `truncated`, `too_long`,
--- `unsupported`).
---
--- # Raises
---
--- Raises if `path` is not a string.
---@param path string the archive's path
---@param opts? std.archive.tar.open_options
---@return std.archive.entry[]|nil entries the entries, as plain tables
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function tar.list(path, opts)
  local r, message, code = tar.open(path, opts)
  if not r then return nil, message, code end
  local list
  list, message, code = extract.list(r)
  r:close()
  return list, message, code
end

return tar
