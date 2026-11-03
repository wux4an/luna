-- Reads, writes, lists and extracts tar and zip archives through one API.
-- [`open`] and [`list`] find the format from the content of an archive,
-- [`writer`] from the extension of its path, and [`create`] writes a tree of
-- files. Each format is also a module of its own, [`@std.archive.tar`] and
-- [`@std.archive.zip`], for a program that needs only one of them.
--
-- Extraction is safe: an entry whose name or link would leave the destination
-- is refused, and nothing is written through a link. Errors are returned as
-- `nil, message, code`.
--
-- # Examples
--
-- ```lua
-- local w = assert(archive.writer("tour.tar.gz"))
-- assert(w:add("release/notes.txt", "Hello\n"))
-- assert(w:finish())
-- local report = assert(archive.extract("tour.tar.gz", "tour-out", { strip = 1 }))
-- report.entries --> 1
-- ```
--
-- # Topics
--
-- ## Reading
-- - [`open`]
-- - [`list`]
--
-- ## Writing
-- - [`writer`]
-- - [`create`]
--
-- ## Extracting
-- - [`extract`]

-- Developer notes: a Lua module over @std.archive.tar, @std.archive.zip, @std.fs
-- and @std.path (internals/specs/std-archive.md).

local tar = require("@std.archive.tar")
local zip = require("@std.archive.zip")
local fs = require("@std.fs")
local path = require("@std.path")

---@class std.archive
local archive = {}

--- Options of the extraction functions: what is extracted, and how.
---
--- # Examples
---
--- ```lua no-run
--- archive.extract("pkg.zip", "out", { strip = 1, skip_unsafe = true })
--- ```
---@class std.archive.extract_options
---@field strip? integer leading components removed from each normalized name (default `0`)
---@field filter? fun(entry: std.archive.entry): boolean `true` for an entry to extract; it sees the normalized name
---@field overwrite? boolean replace files that existed before the run, never through a link (default `false`)
---@field links? "inside"|"any"|false links must stay inside the destination (default), may point anywhere, or are skipped
---@field skip_unsafe? boolean skip a refused entry and list it in the report, instead of stopping (default `false`)
---@field max? integer|false bytes it may read and write; `false` for no limit (default 1 GiB)
---@field entries? integer|false headers it may read; `false` for no limit (default 100 000)

--- What [`extract`] returns: the counts, and the entries it left out.
---
--- # Examples
---
--- ```lua no-run
--- local report = assert(archive.extract("pkg.zip", "out"))
--- print(report.entries, report.bytes, #report.skipped)
--- ```
---@class std.archive.report
---@field entries integer the number of entries extracted
---@field bytes integer the number of bytes written
---@field skipped {name: string, reason: string}[] entries left out: devices, links with `links = false`, refused ones with `skip_unsafe`

-- The format of the archive at `p`: "tar" or "zip", or nil, message, code.
local function detect(p)
  local file, message, code = fs.open(p, "r")
  if not file then return nil, message, code end
  local head = file:read(512) or ""
  file:close()
  if head:sub(1, 2) == "\31\139" or head:sub(1, 4) == "\40\181\47\253" then return "tar" end
  if head:sub(1, 3) == "BZh" then return nil, ("archive: %q: bzip2 compression"):format(p), "unsupported" end
  if head:sub(1, 6) == "\253" .. "7zXZ\0" then return nil, ("archive: %q: xz compression"):format(p), "unsupported" end
  if #head == 512 then
    local stored = head:sub(149, 156):match("^ *([0-7]+)[ %z]")
    if stored then
      local unsigned, signed = 0, 0
      for i = 1, 512 do
        local b = (i >= 149 and i <= 156) and 32 or head:byte(i)
        unsigned, signed = unsigned + b, signed + (b >= 128 and b - 256 or b)
      end
      stored = tonumber(stored, 8)
      if stored == unsigned or stored == signed then return "tar" end
    end
  end
  return "zip"
end

local function opener(func)
  return function(p, ...)
    if type(p) ~= "string" then
      error(
        ("bad argument #1 to 'archive.%s' (string expected, got %s)"):format(func, type(p)), 2)
    end
    local format, message, code = detect(p)
    if not format then return nil, message, code end
    local result
    result, message, code = (format == "tar" and tar or zip)[func](p, ...)
    if not result and format == "zip" and code == "invalid" then
      message = ("archive.%s: %q: neither a tar nor a zip archive (%s)"):format(func, p,
        (message:gsub("^archive%.zip: ", "")))
    end
    return result, message, code
  end
end

---The options of [`open`] and [`list`].
---@class std.archive.open_options
---@field max? integer|false the most bytes it reads; `false` for no limit (default 1 GiB)
---@field entries? integer|false the most headers it reads; `false` for no limit (default 100 000)

--- Returns a reader of the archive at `path`: a tar or a zip, from its content.
---
--- The format comes from the bytes of the file, not from its name. The reader
--- reads at most 1 GiB of data and 100 000 headers, unless `opts.max` or
--- `opts.entries` says otherwise (`false` for no limit). Close the reader with
--- `close` to close its file.
---
--- # Examples
---
--- ```lua
--- local w = assert(archive.writer("pkg.zip"))
--- assert(w:add("README.md", "# pkg\n"))
--- assert(w:finish())
--- local r = assert(archive.open("pkg.zip"))
--- r:next().name --> "README.md"
--- r:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: there is no file at `path`.
--- - `invalid`: the file is neither a tar nor a zip archive.
--- - `unsupported`: the file is compressed with bzip2 or xz.
---
--- ```lua
--- local r, message, code = archive.open("missing.zip")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `path` is not a string.
---
---@type fun(path: string, opts?: std.archive.open_options): (std.archive.tar.reader|std.archive.zip.reader|nil), string?, string?
archive.open = opener("open")

--- Extracts the archive at `path` into `dir`, safely, and returns a report.
---
--- `dir` is created when it is missing. An entry whose name, or whose link,
--- would leave `dir` is refused: extraction stops with `unsafe`, unless
--- `opts.skip_unsafe` lists the entry in the report instead. The options are
--- described by `std.archive.extract_options`.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- local w = assert(archive.writer("release.tar.gz"))
--- assert(w:add("release/notes.txt", "Hello\n"))
--- assert(w:finish())
--- local report = assert(archive.extract("release.tar.gz", "release-out", { strip = 1 }))
--- report.entries --> 1
--- local text = assert(fs.read("release-out/notes.txt"))
--- text --> "Hello\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `unsafe`: an entry would leave `dir`, or it is a link out of it. The message
---   names the entry.
--- - `exists`: a file of the archive is already on disk, and `overwrite` is not set.
--- - `too_long`: the archive is past `max` bytes or `entries` headers.
--- - `invalid`, `truncated` or `unsupported`: the archive is damaged, or it uses a
---   feature this module does not read (see [`open`]).
---
--- Errors of the file system, such as `permission`, come as they are.
---
--- # Raises
---
--- Raises if `path` or `dir` is not a string, or if `opts` has an unknown option
--- or a wrong value.
---
--- # Notes
---
--- - Extraction is not a transaction: what was extracted before an error stays.
--- - Modes keep the permission bits, without setuid, setgid, sticky or group and
---   other write. Ownership is never set.
---
---@type fun(path: string, dir: string, opts?: std.archive.extract_options): std.archive.report?, string?, string?
archive.extract = opener("extract")

--- Returns the entries of the archive at `path` as plain tables.
---
--- Each table has the fields of `std.archive.entry`: `name`, `kind`, `size`,
--- `mode`, `mtime` and `link`, which is set for a link only.
---
--- # Examples
---
--- ```lua
--- local w = assert(archive.writer("pkg.tar"))
--- assert(w:add("README.md", "# pkg\n"))
--- assert(w:finish())
--- local entries = assert(archive.list("pkg.tar"))
--- entries[1].name --> "README.md"
--- entries[1].size --> 6
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`, as [`open`] does, with the codes of a damaged
--- archive: `invalid`, `truncated`, `too_long` and `unsupported`.
---
--- # Raises
---
--- Raises if `path` is not a string.
---
---@type fun(path: string, opts?: std.archive.open_options): std.archive.entry[]?, string?, string?
archive.list = opener("list")

local FORMATS = {
  tar = { tar, "none" }, ["tar.gz"] = { tar, "gzip" }, ["tar.zst"] = { tar, "zstd" }, zip = { zip },
}

local function format_of(target, format)
  if format ~= nil then
    if not FORMATS[format] then
      error(("archive: format: \"tar\", \"tar.gz\", \"tar.zst\" or \"zip\" expected, got %s"):format(tostring(format)), 4)
    end
    return format
  end
  if type(target) == "string" then
    for ext, f in pairs({ [".zip"] = "zip", [".tar"] = "tar", [".tar.gz"] = "tar.gz", [".tgz"] = "tar.gz",
      [".tar.zst"] = "tar.zst", [".tzst"] = "tar.zst" }) do
      if target:sub(- #ext) == ext then return f end
    end
  end
  error(("archive: no format for %s (an extension .tar, .tar.gz, .tgz, .tar.zst, .tzst, .zip, or opts.format)")
    :format(type(target) == "string" and ("%q"):format(target) or "a stream or memory"), 4)
end

local function new_writer(target, opts)
  if type(target) == "table" and target.write == nil and opts == nil then target, opts = nil, target end
  opts = opts or {}
  if type(opts) ~= "table" then error("bad argument #2 to 'archive.writer' (options: a table expected)", 3) end
  for key in pairs(opts) do
    if key ~= "format" and key ~= "level" then
      error(("bad argument #2 to 'archive.writer' (unknown option '%s')"):format(tostring(key)), 3)
    end
  end
  local f = FORMATS[format_of(target, opts.format)]
  if f[1] == zip then return zip.writer(target, { level = opts.level }) end
  return tar.writer(target, { compression = f[2], level = opts.level })
end

---The options of [`writer`].
---@class std.archive.writer_options
---@field format? "tar"|"tar.gz"|"tar.zst"|"zip" the format, instead of the path's extension (default: from the extension)
---@field level? integer the compression level (default: the format's own)

--- Returns a writer of a new archive: to a path, to a stream, or to memory.
---
--- The format comes from the extension of a path (`.tar`, `.tar.gz` or `.tgz`,
--- `.tar.zst` or `.tzst`, `.zip`), or from `opts.format`. A path is written to a
--- temporary file that `finish` renames, so a writer that is closed or that
--- fails leaves nothing. With no target, `finish` returns the bytes. The writer
--- has the methods `add`, `add_file`, `add_dir`, `add_symlink`, `finish` and
--- `close`.
---
--- # Examples
---
--- ```lua
--- local w = assert(archive.writer("hello.tar.gz"))
--- assert(w:add("hello.txt", "Hello\n"))
--- assert(w:finish())
--- ```
---
--- In memory, with the format given:
---
--- ```lua
--- local w = assert(archive.writer({ format = "zip" }))
--- assert(w:add("hello.txt", "Hello\n"))
--- local bytes = assert(w:finish())
--- bytes:sub(1, 2) --> "PK"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the temporary file of a path cannot be made:
--- `not_found` for a missing directory, `permission` for one that cannot be
--- written.
---
--- # Raises
---
--- Raises if `target` is neither a path, a stream nor nothing, if the format
--- cannot be found from the path (`pkg.rar`), if `format` is not known, or if
--- `opts` has an unknown option.
---
--- # Notes
---
--- - A stream receives the bytes as they are written. The caller closes it.
---
---@param target? string|{write: fun(self: any, data: string): any} the path, the stream, or nothing for memory
---@param opts? std.archive.writer_options
---@return std.archive.tar.writer|std.archive.zip.writer|nil writer the writer, or nil when it cannot start
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function archive.writer(target, opts)
  return new_writer(target, opts)
end

local CREATE = { format = true, level = true, base = true, mtime = true, follow = true, filter = true }

---The options of [`create`].
---@class std.archive.create_options
---@field format? string the format, instead of the extension of `out` (default: from the extension)
---@field level? integer the compression level (default: the format's own)
---@field base? string the directory the names are relative to (default `"."`, the current directory)
---@field mtime? number one time for every entry (default: each file's own time)
---@field follow? boolean store what links point to, instead of the links (default `false`)
---@field filter? fun(name: string): boolean `true` for a name to add; a directory left out keeps its contents

--- Writes the archive at `out` with the files and directories in `paths`.
---
--- The names are the paths relative to `opts.base`, the current directory by
--- default. A directory adds its whole tree, walked in byte order of the names,
--- so the same tree gives the same archive. With `opts.mtime`, every entry gets
--- that time. `opts.filter(name)` says what goes in: a directory it leaves out
--- takes its contents along. The archive is written to a temporary file and
--- renamed, so a failure leaves no partial archive.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- assert(fs.write("proj/src/main.lua", "print(1)\n", { parents = true }))
--- assert(archive.create("proj.zip", { "proj" }, { base = ".", mtime = 0 }))
--- local names = {}
--- for _, entry in ipairs(assert(archive.list("proj.zip"))) do names[#names + 1] = entry.name end
--- names --> {"proj/", "proj/src/", "proj/src/main.lua"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: a path in `paths` does not exist.
--- - `invalid`: a file changed size while it was read.
---
--- Errors of the file system, such as `permission` or `no_space`, come as they are.
---
--- # Raises
---
--- Raises if `out` is not a string, if `paths` is not a list of strings, if an
--- option is unknown or wrong, or if a path is outside `base`.
---
--- # Notes
---
--- - The output is never written into the archive, however its path is spelled.
---
---@param out string the archive to write; its format comes from the extension or `opts.format`
---@param paths string[] the files and directories to add
---@param opts? std.archive.create_options
---@return true|nil done true when the archive is written
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function archive.create(out, paths, opts)
  if type(out) ~= "string" then error("bad argument #1 to 'archive.create' (string expected)", 2) end
  if type(paths) ~= "table" then error("bad argument #2 to 'archive.create' (a list of paths expected)", 2) end
  opts = opts or {}
  if type(opts) ~= "table" then error("bad argument #3 to 'archive.create' (options: a table expected)", 2) end
  for key in pairs(opts) do
    if not CREATE[key] then error(("bad argument #3 to 'archive.create' (unknown option '%s')"):format(tostring(key)), 2) end
  end
  if opts.filter ~= nil and type(opts.filter) ~= "function" then
    error("bad argument #3 to 'archive.create' (filter: a function expected)", 2)
  end
  local base = assert(fs.absolute(opts.base or "."))
  local names = {}
  for i, p in ipairs(paths) do
    if type(p) ~= "string" then error(("bad argument #2 to 'archive.create' (paths[%d]: a string expected)"):format(i), 2) end
    local rel = path.relative(base, assert(fs.absolute(p)))
    if not rel or rel == ".." or rel:sub(1, 3) == "../" then
      error(("archive.create: %q is outside base %q"):format(p, base), 2)
    end
    names[i] = rel == "." and "" or rel
  end
  local w, message, code = new_writer(out, { format = opts.format, level = opts.level })
  if not w then return nil, message, code end
  -- Never the output itself, nor its temporary, however their paths are
  -- spelled: by device and inode.
  local function id_of(p)
    local info = fs.lstat(p)
    return info and (tostring(info.device) .. ":" .. tostring(info.inode))
  end
  local outputs = {}
  for _, p in ipairs({ w.out.temp, out }) do
    local id = id_of(p)
    if id then outputs[id] = true end
  end
  local meta = { mtime = opts.mtime, follow = opts.follow }
  local function add(name, abs, kind)
    if kind == "fifo" or kind == "socket" or kind == "char" or kind == "block" then return true end
    if outputs[id_of(abs)] then return true end
    return w:add_file(name, abs, meta)
  end
  local function walk()
    for i, p in ipairs(paths) do
      local abs = assert(fs.absolute(p))
      local info, m, c = (opts.follow and fs.stat or fs.lstat)(abs)
      if not info then return nil, m, c end
      local name = names[i]
      if name ~= "" and (not opts.filter or opts.filter(name)) then
        local ok
        ok, m, c = add(name, abs, info.type)
        if not ok then return nil, m, c end
      end
      if info.type == "dir" and (name == "" or not opts.filter or opts.filter(name)) then
        for entry in fs.walk(abs, { follow = opts.follow }) do
          if entry.err then return nil, entry.err, entry.code end
          local rel = path.relative(base, entry.path) or entry.path
          if opts.filter and not opts.filter(rel) then
            if entry.type == "dir" then entry:skip() end
          else
            local ok
            ok, m, c = add(rel, entry.path, entry.type)
            if not ok then return nil, m, c end
          end
        end
      end
    end
    return true
  end
  -- A writer or a filter that raises leaves no temporary behind.
  local ran, ok, m, c = pcall(walk)
  if not ran then
    w:close()
    error(ok, 0)
  end
  if not ok then
    w:close()
    return nil, m, c
  end
  -- To a path, finish gives true (or nil, message, code).
  local done, message, code = w:finish()
  if not done then return nil, message, code end
  return true
end

return archive
