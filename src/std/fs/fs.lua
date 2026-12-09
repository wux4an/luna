-- Reads, writes, lists and watches files and directories. It replaces Lua's
-- `io` library, which keeps working, and every failure comes with a code.
--
-- A function that can fail returns `nil, message, code`. Wrong arguments and
-- unknown options raise. Paths are strings: [`@std.path`] builds and takes
-- them apart. With [`@std.async`] loaded, [`watch`] and the `wait` of a
-- watcher let other tasks run while they wait.
--
-- # Examples
--
-- ```lua
-- local fs = require("@std.fs")
-- assert(fs.write("notes.txt", "buy milk\n"))
-- assert(fs.append("notes.txt", "call Ada\n"))
-- local lines = {}
-- for line in assert(fs.lines("notes.txt")) do lines[#lines + 1] = line end
-- lines --> {"buy milk", "call Ada"}
-- assert(fs.stat("notes.txt")).size --> 18
-- ```
--
-- # Topics
--
-- ## Reading and writing
-- - [`read`]
-- - [`write`]
-- - [`append`]
-- - [`open`]
-- - [`lines`]
-- - [`std.fs.file`]
--
-- ## Named pipes
-- - [`mkfifo`]
-- - [`fifo`]
-- - [`std.fs.fifo`]
--
-- ## Metadata
-- - [`stat`]
-- - [`lstat`]
-- - [`exists`]
-- - [`is_file`]
-- - [`is_dir`]
-- - [`std.fs.stat`]
--
-- ## Directories
-- - [`list`]
-- - [`mkdir`]
-- - [`walk`]
-- - [`glob`]
-- - [`remove`]
-- - [`std.fs.entry`]
--
-- ## Moving, copying and links
-- - [`rename`]
-- - [`copy`]
-- - [`symlink`]
-- - [`readlink`]
-- - [`link`]
-- - [`chmod`]
-- - [`touch`]
--
-- ## Paths on disk
-- - [`absolute`]
-- - [`realpath`]
-- - [`temp_file`]
-- - [`temp_dir`]
--
-- ## Watching
-- - [`watch`]
-- - [`std.fs.watcher`]
-- - [`std.fs.event`]
--
-- ## Standard streams
-- - [`stdin`]
-- - [`stdout`]
-- - [`stderr`]

-- (Developer note: the native core is src/std/fs/native.c (@std.fs.native);
-- the specs are internals/specs/std-fs.md and std-fs-watch.md.)
local core = require("@std.fs.native")
local path = require("@std.path")

---@class std.fs
local fs = {}

-- Programming errors point at the caller of the public function.
local function arg_error(n, func, expected, value)
  -- 1 this function, 2 the check, 3 the public function, 4 its caller
  error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 4)
end

local function check_string(n, func, value)
  if type(value) ~= "string" then
    arg_error(n, func, "string", value)
  end
end

-- opts: nil or a table whose keys are all in `allowed`.
local function check_options(n, func, opts, allowed)
  if opts == nil then
    return {}
  end
  if type(opts) ~= "table" then
    arg_error(n, func, "table", opts)
  end
  for key in pairs(opts) do
    if not allowed[key] then
      error(("%s: unknown option %q"):format(func, tostring(key)), 3)
    end
  end
  return opts
end

-- A mode as an integer: "644", "0755", "4755" (octal strings; Lua 5.1 has
-- no octal literals) or the raw integer.
local function parse_mode(func, mode)
  if mode == nil then
    return nil
  end
  local value
  if type(mode) == "string" and mode:match("^[0-7][0-7][0-7][0-7]?$") then
    value = tonumber(mode, 8)
  elseif type(mode) == "number" and mode >= 0 and mode <= 4095 and mode % 1 == 0 then
    value = mode
  end
  if not value then
    error(("%s: invalid mode %s (an octal string such as \"644\")"):format(func, tostring(mode)), 3)
  end
  return value
end

--- Reads a whole file and returns its contents as bytes.
---
--- Binary data comes back unchanged, `\0` bytes included. To read a large
--- file in parts, use [`open`] or [`lines`].
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("config.toml", 'port = 8080\n'))
--- fs.read("config.toml") --> 'port = 8080\n'
--- ```
---
--- A file that does not exist fails with `not_found`:
---
--- ```lua
--- local text, message, code = fs.read("missing.txt")
--- code --> "not_found"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `path` does not exist.
--- - `permission`: `path` exists but cannot be read.
--- - `is_dir`: `path` is a directory.
---
--- Other system errors come with their own codes.
---
--- # Notes
---
--- - Blocks the program until the file is read.
---@param path string the file to read
---@return string? contents the whole file, as bytes
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.read(path)
  check_string(1, "read", path)
  return core.read(path, "fs.read")
end

local WRITE_OPTIONS = { parents = true, mode = true, atomic = true }
local APPEND_OPTIONS = { parents = true, mode = true }

---The options of [`write`].
---@class std.fs.write_options
---@field parents? boolean creates the missing directories of `path` (default `false`)
---@field mode? string|integer the permissions of a file that is created, such as `"600"` (default: 666 minus the umask)
---@field atomic? boolean writes a temporary file and renames it over `path` (default `false`)

--- Writes `data` to a file, creating the file or replacing its contents.
---
--- With `atomic`, readers see the old file or its replacement, never a mix. An existing
--- file keeps its mode.
---
--- # Examples
---
--- ```lua
--- assert(fs.write("out/report.txt", "42 lines\n", {parents = true, atomic = true}))
--- fs.read("out/report.txt") --> "42 lines\n"
--- ```
---
--- With `mode`, the permissions are exact, whatever the umask:
---
--- ```lua
--- assert(fs.write("key.pem", "not-a-real-key\n", {mode = "600"}))
--- fs.stat("key.pem").mode --> "600"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: a directory of `path` does not exist, and `parents` is not set.
--- - `permission`: `path` cannot be written.
--- - `is_dir`: `path` is a directory.
---
--- ```lua
--- local ok, message, code = fs.write("missing/report.txt", "x")
--- code --> "not_found"
--- ```
---
--- # Notes
---
--- - Blocks the program until the data is written.
---@param path string the file to write
---@param data string the bytes to write
---@param opts? std.fs.write_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.write(path, data, opts)
  check_string(1, "write", path)
  check_string(2, "write", data)
  opts = check_options(3, "fs.write", opts, WRITE_OPTIONS)
  local mode = parse_mode("fs.write", opts.mode)
  return core.write(path, data, false, mode, opts.atomic, opts.parents, "fs.write")
end

---The options of [`append`].
---@class std.fs.append_options
---@field parents? boolean creates the missing directories of the path (default `false`)
---@field mode? string|integer the permissions of a file that is created, such as `"600"` (default: 666 minus the umask)

--- Appends `data` to a file, creating the file when it is missing.
---
--- Takes the options `parents` and `mode`, as [`write`] does. It has no
--- `atomic` option: an append never replaces the whole file.
---
--- # Examples
---
--- ```lua
--- assert(fs.append("app.log", "started\n"))
--- assert(fs.append("app.log", "stopped\n"))
--- fs.read("app.log") --> "started\nstopped\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: a directory of `path` does not exist, and `parents` is not set.
--- - `permission`: `path` cannot be written.
--- - `is_dir`: `path` is a directory.
---
--- ```lua
--- local ok, message, code = fs.append("missing/app.log", "x")
--- code --> "not_found"
--- ```
---@param path string the file to append to
---@param data string the bytes to append
---@param opts? std.fs.append_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.append(path, data, opts)
  check_string(1, "append", path)
  check_string(2, "append", data)
  opts = check_options(3, "fs.append", opts, APPEND_OPTIONS)
  local mode = parse_mode("fs.append", opts.mode)
  return core.write(path, data, true, mode, false, opts.parents, "fs.append")
end

--- The metadata of a path, as [`stat`] and [`lstat`] return it.
---
--- Times are seconds since the epoch, with their fractions. Integer fields
--- are exact up to 2^53.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("info.txt", "hello\n", {mode = "644"}))
--- local info = assert(fs.stat("info.txt"))
--- info.type --> "file"
--- info.size --> 6
--- info.mode --> "644"
--- ```
---@class std.fs.stat
---@field type "file"|"dir"|"link"|"fifo"|"socket"|"char"|"block" the kind of file
---@field size integer the size in bytes
---@field mode string the permission bits in octal, such as `"644"`; four digits with setuid, setgid or sticky
---@field mtime number the modification time, in seconds since the epoch
---@field atime number the last access time, in seconds since the epoch
---@field ctime number the last change of the status, in seconds since the epoch
---@field uid integer the owner's user id
---@field gid integer the group's id
---@field inode integer the inode number
---@field device integer the number of the device that holds the file
---@field links integer the number of hard links

--- Returns the metadata of a path, following symbolic links.
---
--- Use [`lstat`] to describe a link itself. The result is a [`std.fs.stat`].
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("main.lua", "print(1)\n", {mode = "644"}))
--- local info = assert(fs.stat("main.lua"))
--- info.type --> "file"
--- info.size --> 9
--- ```
---
--- A path that does not exist fails with `not_found`:
---
--- ```lua
--- local info, message, code = fs.stat("missing.lua")
--- code --> "not_found"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist, or it is a broken link.
--- - `permission`: a directory on the way to `p` cannot be searched.
---@param p string the path to describe
---@return std.fs.stat? info the metadata of `p`
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.stat(p)
  check_string(1, "stat", p)
  return core.stat(p, true, "fs.stat")
end

--- Returns the metadata of a path, without following a final symbolic link.
---
--- A link describes itself, with the type `"link"`.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("target.lua", "", {mode = "644"}))
--- # assert(fs.symlink("target.lua", "entry"))
--- fs.lstat("entry").type --> "link"
--- fs.stat("entry").type --> "file"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist.
--- - `permission`: a directory on the way to `p` cannot be searched.
---@param p string the path to describe
---@return std.fs.stat? info the metadata of the link itself
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.lstat(p)
  check_string(1, "lstat", p)
  return core.stat(p, false, "fs.lstat")
end

--- Returns `true` if `p` exists. A link exists only when its target does.
---
--- Never fails: a path that cannot be checked counts as missing.
---
--- # Examples
---
--- ```lua
--- fs.exists("settings.toml") --> false
--- ```
---
--- A file that exists:
---
--- ```lua
--- # assert(fs.write("settings.toml", ""))
--- fs.exists("settings.toml") --> true
--- ```
---@param p string the path to check
---@return boolean exists whether `p` exists
function fs.exists(p)
  check_string(1, "exists", p)
  return core.stat(p, true, "fs.exists") ~= nil
end

--- Returns `true` if `p` is a regular file, following symbolic links.
---
--- Never fails: a path that cannot be checked is not a file.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("readme.md", "# Notes\n"))
--- fs.is_file("readme.md") --> true
--- fs.is_file("docs") --> false
--- ```
---@param p string the path to check
---@return boolean file whether `p` is a regular file
function fs.is_file(p)
  check_string(1, "is_file", p)
  local info = core.stat(p, true, "fs.is_file")
  return info ~= nil and info.type == "file"
end

--- Returns `true` if `p` is a directory, following symbolic links.
---
--- Never fails: a path that cannot be checked is not a directory.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("docs"))
--- fs.is_dir("docs") --> true
--- fs.is_dir("readme.md") --> false
--- ```
---@param p string the path to check
---@return boolean dir whether `p` is a directory
function fs.is_dir(p)
  check_string(1, "is_dir", p)
  local info = core.stat(p, true, "fs.is_dir")
  return info ~= nil and info.type == "dir"
end

--- Returns the names in a directory, sorted bytewise.
---
--- The names exclude `.` and `..`. The order is the same whatever the locale.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("lib/b.lua", "", {parents = true}))
--- # assert(fs.write("lib/a.lua", ""))
--- fs.list("lib") --> {"a.lua", "b.lua"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `dir` does not exist.
--- - `not_dir`: `dir` is a file.
--- - `permission`: `dir` cannot be read.
---@param dir string the directory to list
---@return string[]? names the names in `dir`, sorted bytewise
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.list(dir)
  check_string(1, "list", dir)
  return core.list(dir, "fs.list")
end

local MKDIR_OPTIONS = { parents = true, mode = true }

---The options of [`mkdir`].
---@class std.fs.mkdir_options
---@field parents? boolean creates the missing ancestors too, and accepts a directory that exists, as `mkdir -p` does (default `false`)
---@field mode? string|integer the permissions of each directory that is created, such as `"700"` (default: 777 minus the umask)

--- Creates a directory.
---
--- # Examples
---
--- ```lua
--- assert(fs.mkdir("build/cache", {parents = true}))
--- fs.is_dir("build/cache") --> true
--- ```
---
--- Without `parents`, a directory that exists fails with `exists`:
---
--- ```lua
--- local ok, message, code = fs.mkdir("build/cache")
--- code --> "exists"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `exists`: `p` exists, and `parents` is not set.
--- - `not_found`: a parent of `p` does not exist, and `parents` is not set.
--- - `not_dir`: a parent of `p` is a file.
--- - `permission`: a parent of `p` cannot be written.
---@param p string the directory to create
---@param opts? std.fs.mkdir_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.mkdir(p, opts)
  check_string(1, "mkdir", p)
  opts = check_options(2, "fs.mkdir", opts, MKDIR_OPTIONS)
  local mode = parse_mode("fs.mkdir", opts.mode)
  return core.mkdir(p, mode, opts.parents, "fs.mkdir")
end

-- Removes a tree without following links; a missing path is fine.
local function remove_tree(p)
  local info, err, code = core.stat(p, false, "fs.remove")
  if not info then
    if code == "not_found" then
      return true
    end
    return nil, err, code
  end
  if info.type == "dir" then
    local names
    names, err, code = core.list(p, "fs.remove")
    if not names then
      return nil, err, code
    end
    for _, name in ipairs(names) do
      local ok
      ok, err, code = remove_tree(p .. "/" .. name)
      if not ok then
        return nil, err, code
      end
    end
  end
  local ok
  ok, err, code = core.remove(p, "fs.remove")
  if not ok and code ~= "not_found" then
    return nil, err, code
  end
  return true
end

local REMOVE_OPTIONS = { recursive = true }

---The options of [`remove`].
---@class std.fs.remove_options
---@field recursive? boolean removes a whole tree, and accepts a path that does not exist, as `rm -rf` does (default `false`)

--- Removes a file, a link (never its target) or an empty directory.
---
--- With `recursive`, it refuses `/`, `.` and `..`.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("tmp-build/app.js", "", {parents = true}))
--- assert(fs.remove("tmp-build", {recursive = true}))
--- fs.exists("tmp-build") --> false
--- ```
---
--- A directory with entries is not empty:
---
--- ```lua
--- # assert(fs.write("pkg/lock", "", {parents = true}))
--- local ok, message, code = fs.remove("pkg")
--- code --> "not_empty"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist, and `recursive` is not set.
--- - `not_empty`: `p` is a directory with entries, and `recursive` is not set.
--- - `invalid`: `p` is empty, or `recursive` is set and `p` is `/`, `.` or `..`.
--- - `permission`: the directory of `p` cannot be written.
---@param p string the path to remove
---@param opts? std.fs.remove_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.remove(p, opts)
  check_string(1, "remove", p)
  opts = check_options(2, "fs.remove", opts, REMOVE_OPTIONS)
  if p == "" then
    return nil, "fs.remove: empty path", "invalid"
  end
  if not opts.recursive then
    return core.remove(p, "fs.remove")
  end
  local last = p:gsub("/+$", ""):match("[^/]*$")
  if path.normalize(p) == "/" or last == "." or last == ".." then
    return nil, ("fs.remove: %s: refusing to remove it recursively"):format(p), "invalid"
  end
  return remove_tree(p)
end

--- Renames `from` to `to`, replacing an existing file at `to`.
---
--- Atomic within one file system. Across file systems it fails with
--- `cross_device`: copy the file, then remove the original.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("report.tmp", "r"))
--- assert(fs.rename("report.tmp", "report.txt"))
--- fs.read("report.txt") --> "r"
--- fs.exists("report.tmp") --> false
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `from` does not exist.
--- - `cross_device`: `from` and `to` are on different file systems.
--- - `permission`: a directory involved cannot be changed.
---
--- ```lua
--- local ok, message, code = fs.rename("missing.tmp", "report.txt")
--- code --> "not_found"
--- ```
---@param from string the path to rename
---@param to string where the file goes
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.rename(from, to)
  check_string(1, "rename", from)
  check_string(2, "rename", to)
  return core.rename(from, to, "fs.rename")
end

local function copy_tree(from, to, opts)
  local ok, err, code = core.mkdir(to, nil, false, "fs.copy")
  if not ok then
    -- With overwrite, an existing directory is merged into.
    local existing = code == "exists" and opts.overwrite and core.stat(to, false, "fs.copy")
    if not (existing and existing.type == "dir") then
      return nil, err, code
    end
  end
  local names
  names, err, code = core.list(from, "fs.copy")
  if not names then
    return nil, err, code
  end
  for _, name in ipairs(names) do
    local source, target = from .. "/" .. name, to .. "/" .. name
    local info
    info, err, code = core.stat(source, false, "fs.copy")
    if not info then
      return nil, err, code
    end
    if info.type == "dir" then
      ok, err, code = copy_tree(source, target, opts)
    elseif info.type == "link" then
      local link
      link, err, code = core.readlink(source, "fs.copy")
      if not link then
        return nil, err, code
      end
      if opts.overwrite then
        core.remove(target, "fs.copy")
      end
      ok, err, code = core.symlink(link, target, "fs.copy")
    elseif info.type == "file" then
      ok, err, code = core.copy_file(source, target, opts.overwrite, opts.preserve, "fs.copy")
    else
      return nil, ("fs.copy: %s: cannot copy a %s"):format(source, info.type), "invalid"
    end
    if not ok then
      return nil, err, code
    end
  end
  -- Directories get the default mode; `preserve` copies the source's mode
  -- and time, after the contents (writing into it changes its time).
  if opts.preserve then
    local info
    info, err, code = core.stat(from, true, "fs.copy")
    if info then
      ok, err, code = core.chmod(to, tonumber(info.mode, 8), "fs.copy")
    end
    if ok and info then
      ok, err, code = core.touch(to, info.mtime, "fs.copy")
    end
    if not (ok and info) then
      return nil, err, code
    end
  end
  return true
end

local COPY_OPTIONS = { recursive = true, overwrite = true, preserve = true }

---The options of [`copy`].
---@class std.fs.copy_options
---@field recursive? boolean copies a directory tree, its links copied as links (default `false`)
---@field overwrite? boolean allows `to` to exist; a directory that exists is merged into (default `false`)
---@field preserve? boolean keeps the modes and modification times of the source (default `false`)

--- Copies a file, or a directory tree with `recursive`.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("assets/logo.svg", "<svg/>", {parents = true}))
--- # assert(fs.mkdir("public"))
--- assert(fs.copy("assets", "public/assets", {recursive = true}))
--- fs.read("public/assets/logo.svg") --> "<svg/>"
--- ```
---
--- A directory is copied only with `recursive`:
---
--- ```lua
--- # assert(fs.mkdir("empty-assets"))
--- local ok, message, code = fs.copy("empty-assets", "elsewhere")
--- code --> "is_dir"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `from` does not exist, or the directory of `to` does not.
--- - `exists`: `to` exists, and `overwrite` is not set.
--- - `is_dir`: `from` is a directory, and `recursive` is not set.
--- - `invalid`: a directory is copied into itself, or the tree holds a pipe or a device.
--- - `permission`: `to` cannot be written.
---@param from string the file or directory to copy
---@param to string where the copy goes
---@param opts? std.fs.copy_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.copy(from, to, opts)
  check_string(1, "copy", from)
  check_string(2, "copy", to)
  opts = check_options(3, "fs.copy", opts, COPY_OPTIONS)
  local info, err, code = core.stat(from, true, "fs.copy")
  if not info then
    return nil, err, code
  end
  if info.type ~= "dir" then
    return core.copy_file(from, to, opts.overwrite, opts.preserve, "fs.copy")
  end
  if not opts.recursive then
    return nil, ("fs.copy: %s: is a directory (use recursive = true)"):format(from), "is_dir"
  end
  -- A tree copied into itself would never end.
  local source = core.realpath(from, "fs.copy")
  local parent = core.realpath(path.dirname(to), "fs.copy")
  if source and parent and path.starts_with(path.join(parent, path.basename(to)), source) then
    return nil, ("fs.copy: %s: cannot copy a directory into itself"):format(to), "invalid"
  end
  return copy_tree(from, to, opts)
end

--- Creates a symbolic link `link` that stores `target` as given.
---
--- `target` is not checked: it may not exist.
---
--- # Examples
---
--- ```lua
--- assert(fs.symlink("releases/1.2.0", "current"))
--- fs.readlink("current") --> "releases/1.2.0"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `exists`: `link` exists.
--- - `not_found`: the directory of `link` does not exist.
--- - `permission`: the directory of `link` cannot be written.
---
--- ```lua
--- local ok, message, code = fs.symlink("releases/2.0.0", "current")
--- code --> "exists"
--- ```
---@param target string the path the link stores
---@param link string the link to create
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.symlink(target, link)
  check_string(1, "symlink", target)
  check_string(2, "symlink", link)
  return core.symlink(target, link, "fs.symlink")
end

--- Returns the target that a symbolic link stores.
---
--- # Examples
---
--- ```lua
--- # assert(fs.symlink("releases/2.0.0", "latest"))
--- fs.readlink("latest") --> "releases/2.0.0"
--- ```
---
--- A file is not a link:
---
--- ```lua
--- # assert(fs.write("license.txt", "MIT\n"))
--- local target, message, code = fs.readlink("license.txt")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `link` is not a symbolic link.
--- - `not_found`: `link` does not exist.
---@param link string the symbolic link to read
---@return string? target the path the link stores
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.readlink(link)
  check_string(1, "readlink", link)
  return core.readlink(link, "fs.readlink")
end

--- Creates a hard link `new` to the file `existing`.
---
--- Both names then refer to the same file: a change through one shows in the other.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("license.txt", "MIT\n"))
--- assert(fs.link("license.txt", "LICENSE"))
--- fs.read("LICENSE") --> "MIT\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `existing` does not exist.
--- - `exists`: `new` exists.
--- - `cross_device`: the two names are on different file systems.
--- - `permission`: `existing` is a directory, or the link cannot be made.
---@param existing string the file to link to
---@param new string the name of the link
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.link(existing, new)
  check_string(1, "link", existing)
  check_string(2, "link", new)
  return core.link(existing, new, "fs.link")
end

--- Sets the permissions of `p`.
---
--- `mode` is an octal string such as `"755"`, or the raw integer.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("deploy.sh", "echo\n"))
--- assert(fs.chmod("deploy.sh", "755"))
--- fs.stat("deploy.sh").mode --> "755"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist.
--- - `permission`: the caller does not own `p`.
---@param p string the path to change
---@param mode string|integer the permissions, such as `"755"`
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.chmod(p, mode)
  check_string(1, "chmod", p)
  if mode == nil then
    arg_error(2, "chmod", "string or integer", mode)
  end
  return core.chmod(p, parse_mode("fs.chmod", mode), "fs.chmod")
end

local TOUCH_OPTIONS = { mtime = true }

---The options of [`touch`].
---@class std.fs.touch_options
---@field mtime? number the modification time, in seconds since the epoch (default: the current time)

--- Creates an empty file when `p` is missing, and sets its access and modification times.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("stamps"))
--- assert(fs.touch("stamps/build.stamp", {mtime = 1790000000}))
--- fs.stat("stamps/build.stamp").mtime --> 1790000000
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the directory of `p` does not exist.
--- - `permission`: `p` cannot be written.
---@param p string the file to create or touch
---@param opts? std.fs.touch_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.touch(p, opts)
  check_string(1, "touch", p)
  opts = check_options(2, "fs.touch", opts, TOUCH_OPTIONS)
  if opts.mtime ~= nil and type(opts.mtime) ~= "number" then
    error("fs.touch: mtime must be a number of seconds", 2)
  end
  return core.touch(p, opts.mtime, "fs.touch")
end

--- Returns `p` joined to the current directory, and normalized.
---
--- Links are not resolved, and `p` does not need to exist. An absolute `p`
--- is only normalized.
---
--- # Examples
---
--- ```lua
--- fs.absolute("/srv/app/../main.lua") --> "/srv/main.lua"
--- fs.absolute("notes.txt"):sub(-10) --> "/notes.txt"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` only when the current directory cannot be read,
--- for example after it was removed.
---@param p string the path to make absolute
---@return string? absolute the absolute path
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.absolute(p)
  check_string(1, "absolute", p)
  if path.is_absolute(p) then
    return path.normalize(p)
  end
  local cwd, err, code = core.cwd("fs.absolute")
  if not cwd then
    return nil, err, code
  end
  return path.join(cwd, p)
end

--- Returns the canonical absolute path of `p`, with every link resolved.
---
--- `p` must exist.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("real"))
--- # assert(fs.symlink("real", "link"))
--- fs.realpath("link"):match("[^/]+$") --> "real"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist.
--- - `not_dir`: a directory on the way to `p` is a file.
--- - `loop`: the links of `p` loop.
--- - `permission`: a directory on the way to `p` cannot be searched.
---@param p string the existing path to resolve
---@return string? real the canonical absolute path
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.realpath(p)
  check_string(1, "realpath", p)
  return core.realpath(p, "fs.realpath")
end

local TEMP_OPTIONS = { dir = true, prefix = true, suffix = true }

local function temp(func, opts, is_dir)
  opts = check_options(1, func, opts, TEMP_OPTIONS)
  for _, key in ipairs({ "dir", "prefix", "suffix" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "string" then
      error(("%s: %s must be a string"):format(func, key), 3)
    end
  end
  local dir = opts.dir or os.getenv("TMPDIR")
  if (not dir or dir == "") and package.config:sub(1, 1) == "\\" then
    -- (Windows: the user's temporary directory)
    dir = os.getenv("TEMP") or os.getenv("TMP") or ((os.getenv("SYSTEMROOT") or "C:/Windows") .. "/Temp")
    dir = dir:gsub("\\", "/")
  end
  if not dir or dir == "" then
    dir = "/tmp"
  end
  return core.temp(dir, opts.prefix or "", opts.suffix or "", is_dir, func)
end

---The options of [`temp_file`] and [`temp_dir`].
---@class std.fs.temp_file_options
---@field dir? string the directory of the file or directory (default: `$TMPDIR`, or `/tmp`)
---@field prefix? string the text before the random part of the name (default: empty)
---@field suffix? string the text after the random part of the name (default: empty)

--- Creates an empty file for temporary use, and returns its path.
---
--- The file has mode `600`. The path is `<dir><prefix><random><suffix>`. Removing the file
--- is up to the caller.
---
--- # Examples
---
--- ```lua
--- local file = assert(fs.temp_file({dir = ".", suffix = ".json"}))
--- file:match("%.json$") --> ".json"
--- fs.stat(file).mode --> "600"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `dir` does not exist.
--- - `permission`: `dir` cannot be written.
---@param opts? std.fs.temp_file_options
---@return string? path the path of the file created
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.temp_file(opts)
  return temp("fs.temp_file", opts, false)
end

--- Creates an empty directory for temporary use, and returns its path.
---
--- The directory has mode `700`. Its path is built as for [`temp_file`]. Removing it is up to
--- the caller.
---
--- # Examples
---
--- ```lua
--- local dir = assert(fs.temp_dir({dir = ".", prefix = "build-"}))
--- dir:match("^%./build%-") --> "./build-"
--- fs.stat(dir).mode --> "700"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `dir` does not exist.
--- - `permission`: `dir` cannot be written.
---@param opts? std.fs.temp_file_options
---@return string? path the path of the directory created
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.temp_dir(opts)
  return temp("fs.temp_dir", opts, true)
end

--- One entry of [`walk`]: a file, a directory or a link under the walked directory.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("tree/leaf.txt", "", {parents = true}))
--- local entry = fs.walk("tree")()
--- entry.name --> "leaf.txt"
--- entry.path --> "tree/leaf.txt"
--- entry.depth --> 1
--- ```
---@class std.fs.entry
---@field name string the entry's name, without its directory
---@field path string the walked directory joined with the entry's relative path
---@field type "file"|"dir"|"link"|"fifo"|"socket"|"char"|"block" the kind of the entry; the target's kind with `follow`
---@field size integer the size in bytes
---@field depth integer the level under the walked directory: 1 for its own entries
---@field err string? the message, when the entry could not be read or descended into
---@field code string? the code of `err`, such as `not_found` or `loop`
local Entry = {}
Entry.__index = Entry

-- Internal state of yielded directory entries: children to descend into
-- and the ids of their ancestors (cycle detection). Weak, so entries the
-- caller keeps do not keep the state alive.
local pending = setmetatable({}, { __mode = "k" })
local skipped = setmetatable({}, { __mode = "k" })

--- Stops the walk from descending into this directory.
---
--- Call it on a directory entry before asking for the next one.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("bundle/cache/a.bin", "", {parents = true}))
--- # assert(fs.write("bundle/main.lua", ""))
--- local seen = {}
--- for entry in fs.walk("bundle") do
---   if entry.name == "cache" then entry:skip() end
---   seen[#seen + 1] = entry.path
--- end
--- seen --> {"bundle/cache", "bundle/main.lua"}
--- ```
function Entry:skip()
  skipped[self] = true
end

local WALK_OPTIONS = { hidden = true, max_depth = true, follow = true }

---The options of [`walk`].
---@class std.fs.walk_options
---@field hidden? boolean `false` skips the names that start with `.` (default `true`)
---@field max_depth? integer the deepest level walked; `1` lists only `dir` (default: no limit)
---@field follow? boolean descends into the directories that links point to; a cycle is an entry with the code `loop` (default `false`)

--- Returns an iterator over the entries under `dir`, depth first.
---
--- `dir` itself is not an entry. The entries of each directory are sorted by name.
--- A directory that cannot be read is an entry with `err` and `code`, and the walk goes on.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("project/cache/a.bin", "", {parents = true}))
--- # assert(fs.write("project/main.lua", ""))
--- local paths = {}
--- for entry in fs.walk("project") do paths[#paths + 1] = entry.path end
--- paths --> {"project/cache", "project/cache/a.bin", "project/main.lua"}
--- ```
---
--- With `max_depth`, the walk stops below the first level:
---
--- ```lua
--- local first = {}
--- for entry in fs.walk("project", {max_depth = 1}) do first[#first + 1] = entry.path end
--- first --> {"project/cache", "project/main.lua"}
--- ```
---
--- A directory that does not exist is an entry with its error:
---
--- ```lua
--- local entry = fs.walk("missing")()
--- entry.code --> "not_found"
--- ```
---
--- # Notes
---
--- - Sorts names bytewise, so the order does not depend on the file system.
---@param dir string the directory to walk
---@param opts? std.fs.walk_options
---@return fun(): std.fs.entry? entries the iterator; it returns `nil` at the end
function fs.walk(dir, opts)
  check_string(1, "walk", dir)
  opts = check_options(2, "fs.walk", opts, WALK_OPTIONS)
  local max_depth = opts.max_depth
  if max_depth ~= nil and (type(max_depth) ~= "number" or max_depth < 1 or max_depth % 1 ~= 0) then
    error("fs.walk: max_depth must be a whole number, 1 or more", 2)
  end

  local frames = {}
  local failed -- the single error entry when `dir` itself cannot be walked
  local root, err, code = core.stat(dir, true, "fs.walk")
  if root and root.type ~= "dir" then
    root, err, code = nil, ("fs.walk: %s: not a directory"):format(dir), "not_dir"
  end
  local names
  if root then
    names, err, code = core.list(dir, "fs.walk")
  end
  if names then
    frames[1] = {
      path = dir,
      names = names,
      index = 0,
      depth = 0,
      ancestors = root.inode ~= 0 and { [("%.0f:%.0f"):format(root.device, root.inode)] = true } or {},
    }
  else
    failed = setmetatable({ name = path.basename(dir), path = dir, depth = 0, err = err, code = code }, Entry)
  end

  local last -- the directory entry yielded last, descended into on the next call
  return function()
    if failed then
      local entry = failed
      failed = nil
      return entry
    end
    if last then
      local state = pending[last]
      if state and not skipped[last] then
        frames[#frames + 1] = {
          path = last.path,
          names = state.children,
          index = 0,
          depth = last.depth,
          ancestors = state.ancestors,
        }
      end
      pending[last] = nil
      last = nil
    end
    while #frames > 0 do
      local frame = frames[#frames]
      frame.index = frame.index + 1
      local name = frame.names[frame.index]
      if not name then
        frames[#frames] = nil
      elseif opts.hidden ~= false or name:sub(1, 1) ~= "." then
        local p = path.join(frame.path, name)
        local entry = setmetatable({ name = name, path = p, depth = frame.depth + 1 }, Entry)
        local info, info_err, info_code = core.stat(p, false, "fs.walk")
        if not info then
          entry.err, entry.code = info_err, info_code -- vanished meanwhile
          return entry
        end
        if info.type == "link" and opts.follow then
          info = core.stat(p, true, "fs.walk") or info -- a broken link stays a link
        end
        entry.type, entry.size = info.type, info.size
        if info.type == "dir" and (not max_depth or entry.depth < max_depth) then
          -- (an inode of 0 is an identity the system could not give, as on Windows: it names no directory twice; the
          -- number is written in full: `..` would give it 14 digits, and Windows' file ids have more)
          local id = info.inode ~= 0 and ("%.0f:%.0f"):format(info.device, info.inode) or false
          if id and frame.ancestors[id] then
            entry.err = ("fs.walk: %s: a link to one of its own ancestors"):format(p)
            entry.code = "loop"
          else
            local children, list_err, list_code = core.list(p, "fs.walk")
            if children then
              pending[entry] = {
                children = children,
                ancestors = setmetatable(id and { [id] = true } or {}, { __index = frame.ancestors }),
              }
              last = entry
            else
              entry.err, entry.code = list_err, list_code
            end
          end
        end
        return entry
      end
    end
    return nil
  end
end

local GLOB_OPTIONS = { hidden = true, ignore_errors = true }

-- The existing paths matching one glob without braces (unsorted, maybe
-- repeated), or nil, err, code.
local function glob_one(pattern, opts)
  local components = {}
  for c in pattern:gmatch("[^/]+") do components[#components + 1] = c end

  local function child(base, name)
    if base == "" then
      return name
    end
    return base == "/" and "/" .. name or base .. "/" .. name
  end
  -- The names in `base`; a missing path or a file has none.
  local function names_in(base)
    local names, err, code = core.list(base == "" and "." or base, "fs.glob")
    if names then
      return names
    end
    if code == "not_found" or code == "not_dir" or opts.ignore_errors then
      return {}
    end
    return nil, err, code
  end
  local visible = function(name)
    return opts.hidden or name:sub(1, 1) ~= "."
  end

  local bases = { pattern:sub(1, 1) == "/" and "/" or "" }
  for i, component in ipairs(components) do
    local is_last = i == #components
    local found = {}
    if component == "**" then
      for _, base in ipairs(bases) do
        if not is_last then
          found[#found + 1] = base
        end
        local stack = { base }
        while #stack > 0 do
          local dir = table.remove(stack)
          local names, err, code = names_in(dir)
          if not names then
            return nil, err, code
          end
          for _, name in ipairs(names) do
            if visible(name) then
              local p = child(dir, name)
              local info = core.stat(p, false, "fs.glob") -- links are not followed
              if is_last then
                found[#found + 1] = p
              end
              if info and info.type == "dir" then
                if not is_last then
                  found[#found + 1] = p
                end
                stack[#stack + 1] = p
              end
            end
          end
        end
      end
    elseif component:find("[%*%?%[\\]") then
      for _, base in ipairs(bases) do
        local names, err, code = names_in(base)
        if not names then
          return nil, err, code
        end
        for _, name in ipairs(names) do
          if core.match(component, name, not opts.hidden) then
            found[#found + 1] = child(base, name)
          end
        end
      end
    else
      for _, base in ipairs(bases) do
        found[#found + 1] = child(base, component)
      end
    end
    bases = found
  end

  local results = {}
  for _, p in ipairs(bases) do
    if p ~= "" and core.stat(p, false, "fs.glob") then
      results[#results + 1] = p
    end
  end
  return results
end

---The options of [`glob`].
---@class std.fs.glob_options
---@field hidden? boolean matches the names that start with `.` without a `.` in the pattern (default `false`)
---@field ignore_errors? boolean skips a directory that cannot be read, instead of failing (default `false`)

--- Returns the paths that match `pattern`, sorted bytewise.
---
--- Components are glob patterns: `*`, `?`, `[...]`, `{a,b}` and `\` escapes.
--- `**` as a whole component matches zero or more directories, and as the last
--- component it matches everything below. No match gives an empty list.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("site/index.html", "", {parents = true}))
--- # assert(fs.write("site/app.js", ""))
--- # assert(fs.write("site/lib/util.js", "", {parents = true}))
--- # assert(fs.write("site/.cache", ""))
--- fs.glob("site/*.js") --> {"site/app.js"}
--- fs.glob("site/**/*.js") --> {"site/app.js", "site/lib/util.js"}
--- ```
---
--- Names that start with `.` are left out unless the pattern names them:
---
--- ```lua
--- fs.glob("site/*") --> {"site/app.js", "site/index.html", "site/lib"}
--- fs.glob("site/*.{html,js}") --> {"site/app.js", "site/index.html"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `pattern` is empty, is malformed, or expands to too many alternatives.
--- - `permission`: a directory of the pattern cannot be read, and `ignore_errors` is not set.
---
--- ```lua
--- local paths, message, code = fs.glob("site/[")
--- code --> "invalid"
--- ```
---@param pattern string the glob pattern
---@param opts? std.fs.glob_options
---@return string[]? paths the matching paths, sorted bytewise
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.glob(pattern, opts)
  check_string(1, "glob", pattern)
  opts = check_options(2, "fs.glob", opts, GLOB_OPTIONS)
  if pattern == "" then
    return nil, "fs.glob: empty pattern", "invalid"
  end
  local problem = core.glob_check(pattern)
  local alternatives = not problem and core.glob_expand(pattern)
  if problem or not alternatives then
    local _, err = core.glob_expand(pattern)
    return nil, ("fs.glob: invalid pattern %q: %s"):format(pattern, problem or err), "invalid"
  end
  local results, seen = {}, {}
  for _, alternative in ipairs(alternatives) do
    local found, err, code = glob_one(alternative, opts)
    if not found then
      return nil, err, code
    end
    for _, p in ipairs(found) do
      if not seen[p] then
        seen[p] = true
        results[#results + 1] = p
      end
    end
  end
  return core.sort(results)
end

-- --- Watching -------------------------------------------------------------------------

--- A change of one path in a batch of [`watch`] events.
---
--- # Examples
---
--- ```lua no-run
--- # local watcher ---@type std.fs.watcher
--- for _, event in ipairs(assert(watcher:wait())) do
---   if event.kind == "remove" then print("gone:", event.path) end
--- end
--- ```
---@class std.fs.event
---@field path string the watched path, or that path joined with the entry's relative path
---@field kind "create"|"modify"|"remove" what happened over the batch: appeared, changed or disappeared

--- A watch on files and directories, as [`watch`] returns it.
---
--- A watcher reports changes in batches, through `wait`, or one event at a time, through `events`.
---
--- # Examples
---
--- ```lua no-run
--- # local watcher ---@type std.fs.watcher
--- for _, event in ipairs(assert(watcher:wait())) do print(event.kind, event.path) end
--- ```
---@class std.fs.watcher
---@field backend "inotify"|"notify"|"poll" the system's notifications (`inotify` on Linux, `notify` on Windows) or `poll` when polling is used
---@field package _recursive boolean
---@field package _debounce number seconds
---@field package _interval number seconds between polls
local Watcher = {}
Watcher.__index = Watcher

-- What a snapshot compares. A directory is only created or removed, never
-- modified: its mtime changes with its entries, which are watched (or
-- not) on their own.
local function same(a, b)
  if a.type ~= b.type or a.inode ~= b.inode then
    return false
  end
  return a.type == "dir" or (a.size == b.size and a.mtime == b.mtime)
end

-- Adds to `snapshot` the state of `p` and, for a directory, of its entries
-- (all of them below with `recursive`). Links are not followed.
local function scan(snapshot, p, is_watched_dir, recursive)
  local info = core.stat(p, false, "fs.watch")
  snapshot[p] = info or false
  if not info or info.type ~= "dir" or not is_watched_dir then
    return
  end
  local names = core.list(p, "fs.watch")
  for _, name in ipairs(names or {}) do
    local child = path.join(p, name)
    local child_info = core.stat(child, false, "fs.watch")
    snapshot[child] = child_info or false
    if recursive and child_info and child_info.type == "dir" then
      scan(snapshot, child, true, true)
    end
  end
end

-- The current state of what is watched, keeping the recorded state of every
-- path the snapshot already had: changes since the last batch stay pending
-- (add and remove must not hide them). New paths take their current state.
function Watcher:_rebase()
  local current = self:_snapshot()
  local old = self._snapshot_state
  for p, state in pairs(old) do
    -- Gone since (a pending remove) or still there: the old state, if
    -- the path is still covered by a watch.
    if current[p] ~= nil or self:_covers(p) then
      current[p] = state
    end
  end
  self._snapshot_state = current
end

-- Whether `p` is watched: itself, an entry of a watched directory, or
-- below a recursive one.
function Watcher:_covers(p)
  local dir = path.dirname(p)
  for w, spec in pairs(self._watched) do
    if p == w or (spec.dir and (dir == w or (spec.recursive and path.starts_with(p, w)))) then
      return true
    end
  end
  return false
end

-- The state of everything watched, as {path = stat | false}. With inotify,
-- the directories to be notified about follow it: the directory of each
-- watched file, each watched directory and, recursively, its
-- subdirectories.
function Watcher:_snapshot()
  local snapshot = {}
  for p, spec in pairs(self._watched) do
    scan(snapshot, p, spec.dir, spec.recursive)
  end
  if self._notify then
    self:_sync(snapshot)
  end
  return snapshot
end

function Watcher:_sync(snapshot)
  local wanted = {}
  for p, spec in pairs(self._watched) do
    if spec.dir then
      wanted[p] = true
      if spec.recursive then
        local prefix = p == "/" and "/" or p .. "/"
        for q, info in pairs(snapshot) do
          if info and info.type == "dir" and q:sub(1, #prefix) == prefix then
            wanted[q] = true
          end
        end
      end
    else
      wanted[path.dirname(p)] = true
    end
  end
  for dir in pairs(wanted) do
    if not self._dirs[dir] then
      local wd, _, code = self._notify:add(dir)
      if wd then
        self._dirs[dir] = wd
      elseif code ~= "not_found" and code ~= "not_dir" then
        -- The system's limits: fall back to polling, which needs nothing.
        self._notify:close()
        self._notify, self._dirs, self.backend = nil, {}, "poll"
        return
      end
    end
  end
  for dir, wd in pairs(self._dirs) do
    if not wanted[dir] then
      self._notify:rm(wd)
      self._dirs[dir] = nil
    end
  end
end

-- One event per path whose state differs between `before` and `after`,
-- sorted bytewise by path.
local function diff(before, after)
  local kinds = {}
  for p, a in pairs(before) do
    local b = after[p]
    if a and b then
      if not same(a, b) then
        kinds[p] = "modify"
      end
    elseif a then
      kinds[p] = "remove"
    end
  end
  for p, b in pairs(after) do
    if b and not before[p] then
      kinds[p] = "create"
    end
  end
  local paths = {}
  for p in pairs(kinds) do
    paths[#paths + 1] = p
  end
  core.sort(paths)
  local events = {}
  for i, p in ipairs(paths) do
    events[i] = { path = p, kind = kinds[p] }
  end
  return events
end

local function check_watcher(self, method)
  if getmetatable(self) ~= Watcher then
    error(("bad self to '%s' (fs.watcher expected)"):format(method), 3)
  end
  if self._closed then
    error(("watcher:%s: closed watcher"):format(method), 3)
  end
end

---The options of [`add`].
---@class std.fs.add_options
---@field recursive? boolean watches every directory below `p` (default: the watcher's own)

--- Watches one more path: a file that may not exist yet, or a directory.
---
--- A file that does not exist yet needs its directory to exist. With `recursive`,
--- every directory below a watched directory is watched too.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("outbox"))
--- local watcher = assert(fs.watch("outbox"))
--- assert(watcher:add("outbox/report.txt"))
--- watcher:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the directory of `p` does not exist.
--- - `not_dir`: the directory of `p` is a file.
--- - `permission`: `p` cannot be read.
---@param p string the path to watch
---@param opts? std.fs.add_options
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function Watcher:add(p, opts)
  check_watcher(self, "add")
  check_string(1, "add", p)
  opts = check_options(2, "watcher:add", opts, { recursive = true })
  local info = core.stat(p, true, "fs.watch")
  if not info then
    -- A file that does not exist yet: its directory must.
    local dir_info, err, code = core.stat(path.dirname(p), true, "fs.watch")
    if not dir_info then
      return nil, err, code
    end
    if dir_info.type ~= "dir" then
      return nil, ("fs.watch: %s: not a directory"):format(path.dirname(p)), "not_dir"
    end
  end
  local recursive = opts.recursive
  if recursive == nil then
    recursive = self._recursive
  end
  self._watched[p] = { dir = info ~= nil and info.type == "dir", recursive = recursive and true or false }
  self:_rebase()
  return true
end

--- Stops watching a path. A path that is not watched is fine.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("drop"))
--- local watcher = assert(fs.watch("drop"))
--- watcher:remove("drop") --> true
--- watcher:close()
--- ```
---@param p string the path to stop watching
---@return true ok always `true`
function Watcher:remove(p)
  check_watcher(self, "remove")
  check_string(1, "remove", p)
  self._watched[p] = nil
  self:_rebase()
  return true
end

--- Waits for the next batch of changes, and returns its events.
---
--- The events hold one entry per changed path, sorted by path. Waits as long as
--- it takes when `timeout` is nil. Returns `{}` when `timeout` passes first.
---
--- # Examples
---
--- ```lua no-run
--- # local watcher ---@type std.fs.watcher
--- for _, event in ipairs(assert(watcher:wait(5))) do print(event.kind, event.path) end
--- ```
---
--- # Notes
---
--- - With [`@std.async`] loaded, the wait lets other tasks run. Without it, the program blocks.
---@param timeout? number seconds to wait; waits as long as it takes when nil
---@return std.fs.event[]? events one event per changed path, sorted by path
function Watcher:wait(timeout)
  check_watcher(self, "wait")
  if timeout ~= nil and (type(timeout) ~= "number" or timeout < 0) then
    error("watcher:wait: timeout must be a number of seconds, 0 or more", 2)
  end
  local started = core.clock()
  local base = self._snapshot_state
  local last = base
  local batch_started, quiet_since
  while true do
    local now = core.clock()
    -- How long to wait for a wake-up: the rest of the quiet window in a
    -- batch, else the rest of the timeout (nil: as long as it takes).
    local wait_for
    if batch_started then
      wait_for = math.max(0, math.min(self._debounce - (now - quiet_since), 1 - (now - batch_started)))
    elseif timeout then
      wait_for = timeout - (now - started)
      if wait_for <= 0 then
        return {}
      end
    end
    -- With @std.async loaded (never required here), other tasks run
    -- while it waits.
    local async = package.loaded["@std.async"]
    local woke = true
    if self._notify and async then
      woke = async.readable(self._notify:fd(), wait_for) and self._notify:wait(0) or false
    elseif self._notify then
      woke = self._notify:wait(wait_for)
    else
      local pause = wait_for and math.min(self._interval, wait_for) or self._interval
      if async then async.sleep(pause) else core.pause(pause) end
    end
    local current = woke and self:_snapshot() or last
    now = core.clock()
    if #diff(last, current) > 0 then
      last = current
      batch_started = batch_started or now
      quiet_since = now
    end
    if batch_started and (now - quiet_since >= self._debounce or now - batch_started >= 1) then
      local events = diff(base, last)
      self._snapshot_state = last
      -- A watched directory that is gone is no longer watched.
      for p, spec in pairs(self._watched) do
        if spec.dir and not last[p] then
          self._watched[p] = nil
        end
      end
      if #events > 0 then
        return events
      end
      base, batch_started = last, nil -- created and removed again: nothing happened
    end
  end
end

--- Returns an iterator over the events, one at a time, waiting for each batch.
---
--- The iterator runs until the watcher is closed. Calling it after [`close`] raises.
---
--- # Examples
---
--- ```lua no-run
--- # local watcher ---@type std.fs.watcher
--- for event in watcher:events() do print(event.kind, event.path) end
--- ```
---@return fun(): std.fs.event iterator the next event, waiting for it
function Watcher:events()
  check_watcher(self, "events")
  local queue, at = {}, 1
  return function()
    while at > #queue do
      queue, at = assert(self:wait()), 1
    end
    at = at + 1
    return queue[at - 1]
  end
end

--- Stops watching and releases the system's watch. Closing twice is fine.
---
--- # Examples
---
--- ```lua
--- # assert(fs.mkdir("shelf"))
--- local watcher = assert(fs.watch("shelf"))
--- watcher:close() --> true
--- watcher:close() --> true
--- ```
---@return true ok always `true`
function Watcher:close()
  if not self._closed then
    self._closed = true
    self._watched = {}
    if self._notify then
      self._notify:close()
      self._notify = nil
    end
  end
  return true
end

local WATCH_OPTIONS = { recursive = true, debounce = true, poll = true }

---The options of [`watch`].
---@class std.fs.watch_options
---@field recursive? boolean watches the whole tree of each directory (default `false`)
---@field debounce? number the quiet time in seconds that ends a batch (default `0.05`)
---@field poll? boolean|number polls instead of the system's notifications: `true` polls every 0.25 seconds, a number sets the interval in seconds (default `false`)

--- Watches files and directories for changes, and returns a watcher.
---
--- `paths` is a path, an array of paths, or nil to add paths later with
--- `watcher:add`. Each batch has one event per path, from its state before and
--- after the batch: `create`, `modify` or `remove`. An atomic save, which renames
--- a temporary file over the original, is a `modify`.
---
--- The system's notifications (inotify on Linux, ReadDirectoryChangesW on Windows) are used when the system
--- has them, and polling otherwise (macOS).
---
--- # Examples
---
--- ```lua no-run
--- local watcher = assert(fs.watch({"src", "Luna.toml"}, {recursive = true}))
--- for event in watcher:events() do print(event.kind, event.path) end
--- ```
---
--- The watcher names the backend it uses:
---
--- ```lua
--- # assert(fs.mkdir("inbox"))
--- local watcher = assert(fs.watch("inbox"))
--- watcher.backend == "inotify" or watcher.backend == "notify" or watcher.backend == "poll" --> true
--- watcher:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when a path cannot be watched, with the codes
--- [`add`] returns.
---@param paths? string|string[] a path or an array of paths to watch; nil watches nothing yet
---@param opts? std.fs.watch_options
---@return std.fs.watcher? watcher the watcher
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.watch(paths, opts)
  opts = check_options(2, "fs.watch", opts, WATCH_OPTIONS)
  if type(paths) == "string" then
    paths = { paths }
  elseif paths ~= nil and type(paths) ~= "table" then
    arg_error(1, "watch", "string or table", paths)
  end
  local debounce = opts.debounce or 0.05
  if type(debounce) ~= "number" or debounce < 0 then
    error("fs.watch: debounce must be a number of seconds, 0 or more", 2)
  end
  local interval = 0.25
  if type(opts.poll) == "number" then
    if opts.poll <= 0 then
      error("fs.watch: poll must be true or an interval in seconds", 2)
    end
    interval = opts.poll
  end
  local watcher = setmetatable({
    backend = "poll",
    _watched = {},
    _snapshot_state = {},
    _recursive = opts.recursive and true or false,
    _debounce = debounce,
    _interval = interval,
    _dirs = {},
  }, Watcher)
  if not opts.poll then
    -- The system's notifications when it has them (inotify, ReadDirectoryChangesW); polling otherwise.
    watcher._notify = core.notify()
    if watcher._notify then
      watcher.backend = core.notify_backend or "inotify"
    end
  end
  for _, p in ipairs(paths or {}) do
    if type(p) ~= "string" then
      arg_error(1, "watch", "array of strings", p)
    end
    local ok, err, code = watcher:add(p)
    if not ok then
      return nil, err, code
    end
  end
  return watcher
end

--- An open file, from [`open`], or one of the standard streams.
---
--- A file object is read and written through its methods, such as `read_line`,
--- `write` and `close`. Reading a file opened for writing, or writing one opened
--- for reading, raises.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("minutes.txt", "one\ntwo\n"))
--- local file = assert(fs.open("minutes.txt"))
--- file:read_line() --> "one"
--- file:read_all() --> "two\n"
--- file:close()
--- ```
---@class std.fs.file
---@field path string the path it was opened with; `<stdin>`, `<stdout>` or `<stderr>` for the streams
--- Reads up to `n` bytes, and returns them as a string.
---
--- It returns fewer bytes when fewer are left, and `nil` with no message at the end of the file. The
--- read blocks until the data is there.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-read.txt", "abcdef"))
--- local file = assert(fs.open("handle-read.txt"))
--- file:read(3) --> "abc"
--- file:read(10) --> "def"
--- file:read(1) --> nil
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system fails the read: `code` tells why.
---
--- # Raises
---
--- Raises if `n` is not greater than 0, or the file is not open for reading.
---@field read fun(self: std.fs.file, n: integer): string?, string?, string? up to `n` bytes
--- Returns the next line, without its `\n`, or `nil` at the end of the file.
---
--- A `\r` before the `\n` stays in the line. A last line without `\n` is returned too.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-lines.txt", "one\r\ntwo\nthree"))
--- local file = assert(fs.open("handle-lines.txt"))
--- file:read_line() --> "one\r"
--- file:read_line() --> "two"
--- file:read_line() --> "three"
--- file:read_line() --> nil
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system fails the read: `code` tells why.
---@field read_line fun(self: std.fs.file): string?, string?, string? the next line
--- Returns the rest of the file as a string, which is `""` at the end of the file.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-all.txt", "one\ntwo\n"))
--- local file = assert(fs.open("handle-all.txt"))
--- file:read_line() --> "one"
--- file:read_all() --> "two\n"
--- file:read_all() --> ""
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system fails the read: `code` tells why.
---@field read_all fun(self: std.fs.file): string?, string?, string? the rest of the file
--- Returns an iterator over the remaining lines, without their `\n`.
---
--- The iterator raises on a read error. The file stays open: close it when you are done.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-iter.txt", "a\nb\nc\n"))
--- local file = assert(fs.open("handle-iter.txt"))
--- local rest = {}
--- for line in file:lines() do rest[#rest + 1] = line end
--- rest --> {"a", "b", "c"}
--- file:close()
--- ```
---@field lines fun(self: std.fs.file): fun(): string? the remaining lines
--- Writes strings and numbers to the file, and returns `true`.
---
--- Numbers are written as `io.write` writes them. The data may not reach the system until [`flush`]
--- or [`close`] is called.
---
--- # Examples
---
--- ```lua
--- local file = assert(fs.open("handle-write.txt", "w"))
--- file:write("total: ", 42, "\n") --> true
--- file:close()
--- fs.read("handle-write.txt") --> "total: 42\n"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system refuses the data, for example when the disk is full.
---
--- # Raises
---
--- Raises for a value that is neither a string nor a number, or when the file is not open for writing.
---@field write fun(self: std.fs.file, ...: string|number): true?, string?, string? writes strings and numbers
--- Moves the position of the file, and returns the new position.
---
--- `whence` is `"set"` (the default, from the start), `"current"` or `"end"`. `offset` counts bytes from
--- it, and defaults to 0.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-seek.txt", "abcdef"))
--- local file = assert(fs.open("handle-seek.txt"))
--- file:seek(2, "set") --> 2
--- file:read(2) --> "cd"
--- file:seek(0, "end") --> 6
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system cannot move the position, for example on a pipe.
---@field seek fun(self: std.fs.file, offset?: integer, whence?: "set"|"current"|"end"): integer?, string?, string? moves the position
--- Writes the data that the program holds to the system, and returns `true`.
---
--- Other programs see the data after a flush. A flush does not wait for the data to reach the disk:
--- [`sync`] does.
---
--- # Examples
---
--- ```lua
--- local file = assert(fs.open("handle-flush.txt", "w"))
--- file:write("draft") --> true
--- file:flush() --> true
--- fs.read("handle-flush.txt") --> "draft"
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system refuses the data.
---@field flush fun(self: std.fs.file): true?, string?, string? writes the data to the system
--- Writes the data to the disk, and returns `true` once it is there.
---
--- It flushes the file, then calls `fsync`.
---
--- # Examples
---
--- ```lua
--- local file = assert(fs.open("handle-sync.txt", "w"))
--- file:write("saved") --> true
--- file:sync() --> true
--- file:close()
--- fs.read("handle-sync.txt") --> "saved"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system cannot store the data, for example when the disk is full.
---@field sync fun(self: std.fs.file): true?, string?, string? writes the data to the disk
--- Returns the metadata of the open file, as `fs.stat` returns it for a path.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-stat.txt", "abcdef"))
--- local file = assert(fs.open("handle-stat.txt"))
--- file:stat().size --> 6
--- file:stat().type --> "file"
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system cannot describe the file.
---@field stat fun(self: std.fs.file): std.fs.stat?, string?, string? the metadata of the file
--- Closes the file, and returns `true`.
---
--- Closing a closed file is fine. Every other method raises on a closed file.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-close.txt", "done"))
--- local file = assert(fs.open("handle-close.txt"))
--- file:close() --> true
--- file:close() --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the file is a standard stream, which cannot be closed.
---@field close fun(self: std.fs.file): true?, string?, string? closes the file
--- Returns `true` if the file is a terminal.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-tty.txt", ""))
--- local file = assert(fs.open("handle-tty.txt"))
--- file:is_terminal() --> false
--- file:close()
--- ```
---@field is_terminal fun(self: std.fs.file): boolean whether the file is a terminal
--- Returns the number that the system gives the open file.
---
--- Pass it to [`@std.tty`] or to other system calls.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("handle-fd.txt", ""))
--- local file = assert(fs.open("handle-fd.txt"))
--- type(file:fd()) --> "number"
--- file:close()
--- ```
---@field fd fun(self: std.fs.file): integer the number the system gives the file

local HOW = { r = true, w = true, a = true, rw = true, x = true }
local OPEN_OPTIONS = { mode = true, parents = true }

--- Opens a file and returns a file object for it.
---
--- `how` says what the file is opened for:
---
--- - `"r"` (default) reads a file that exists.
--- - `"w"` writes; creates the file, or truncates it when it exists.
--- - `"a"` appends; creates the file when it is missing.
--- - `"rw"` reads and writes a file that exists, and keeps its contents.
--- - `"x"` writes a file that does not exist yet; fails with `exists` otherwise.
---
--- # Examples
---
--- ```lua
--- local log = assert(fs.open("journal.log", "a"))
--- log:write("started at ", 2026, "\n")
--- log:close()
--- fs.read("journal.log") --> "started at 2026\n"
--- ```
---
--- With `read_line`, a file is read line by line:
---
--- ```lua
--- # assert(fs.write("data.csv", "a,b\n1,2\n"))
--- local file = assert(fs.open("data.csv"))
--- file:read_line() --> "a,b"
--- file:read_line() --> "1,2"
--- file:read_line() --> nil
--- file:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist, for `"r"` and `"rw"`; or a directory of `p` does not exist, and `parents` is not set.
--- - `exists`: `how` is `"x"` and `p` exists.
--- - `is_dir`: `p` is a directory.
--- - `not_dir`: a directory on the way to `p` is a file.
--- - `permission`: `p` cannot be opened as asked.
---
--- ```lua
--- local file, message, code = fs.open("missing.txt")
--- code --> "not_found"
--- ```
---
--- # Raises
---
--- Raises if `how` is not `"r"`, `"w"`, `"a"`, `"rw"` or `"x"`.
---
--- ```lua should-raise
--- fs.open("data.csv", "z")
--- ```
---@param p string the file to open
---@param how? "r"|"w"|"a"|"rw"|"x" what the file is opened for; `"r"` by default
---@param opts? std.fs.append_options
---@return std.fs.file? file the file object
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.open(p, how, opts)
  check_string(1, "open", p)
  how = how or "r"
  if not HOW[how] then
    error(("fs.open: invalid how %q (r, w, a, rw or x)"):format(tostring(how)), 2)
  end
  opts = check_options(3, "fs.open", opts, OPEN_OPTIONS)
  local mode = parse_mode("fs.open", opts.mode)
  return core.open(p, how, mode, opts.parents, "fs.open")
end

--- A named pipe (FIFO), opened to read and write without blocking. See [`fifo`].
---
--- A pipe is a file that carries bytes from one program to another. This object never waits: a read with
--- nothing to read and a write into a full pipe answer at once, so a program waits for the pipe's
--- [`fd`] with [`@std.async`] (`async.readable`, `async.writable`) and then reads or writes. It is opened
--- for both ways, so the reader never sees the end of the file, whoever closes the other end.
---@class std.fs.fifo
--- Returns the number that the system gives the pipe.
---
--- Wait for it with `async.readable(fd)` before a read, and `async.writable(fd)` when a write took nothing.
---
--- # Examples
---
--- ```lua
--- local pipe = assert(fs.mkfifo("fd.fifo") and fs.fifo("fd.fifo"))
--- type(pipe:fd()) --> "number"
--- pipe:close()
--- ```
---@field fd fun(self: std.fs.fifo): integer the number the system gives the pipe
--- Tells whether the program at the other end of the pipe has gone.
---
--- On Windows a pipe that had a client connected answers `true` once that client closed its end or died, and the
--- data it left has been read. Anywhere else, and before a client connected, it answers `false`: the other
--- systems know a program by its process, not by its pipe.
---
--- # Examples
---
--- ```lua
--- local pipe = assert(fs.mkfifo("gone.fifo") and fs.fifo("gone.fifo"))
--- pipe:gone() --> false
--- pipe:close()
--- ```
---@field gone fun(self: std.fs.fifo): boolean whether a client that was connected has gone
--- Reads up to `n` bytes, and returns what is there now.
---
--- It returns `""` when nothing is there: wait for the descriptor to be readable and read again.
---
--- # Examples
---
--- ```lua
--- local pipe = assert(fs.mkfifo("read.fifo") and fs.fifo("read.fifo"))
--- pipe:read(10) --> ""
--- pipe:write("hello") --> 5
--- pipe:read(10) --> "hello"
--- pipe:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system refuses the read.
---@field read fun(self: std.fs.fifo, n: integer): string?, string?, string? what is in the pipe, or `""`
--- Writes as much of `data` as the pipe takes now, and returns how many bytes it took.
---
--- It returns `0` when the pipe is full. A caller that must write all of it waits for the descriptor to
--- be writable and writes the rest.
---
--- # Examples
---
--- ```lua
--- local pipe = assert(fs.mkfifo("write.fifo") and fs.fifo("write.fifo"))
--- pipe:write("abc") --> 3
--- pipe:read(2) --> "ab"
--- pipe:read(2) --> "c"
--- pipe:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system refuses the data.
---@field write fun(self: std.fs.fifo, data: string): integer?, string?, string? how many bytes were written
--- Closes the pipe, and returns `true`.
---
--- Closing a closed pipe is fine. Every other method raises on a closed pipe.
---
--- # Examples
---
--- ```lua
--- local pipe = assert(fs.mkfifo("close.fifo") and fs.fifo("close.fifo"))
--- pipe:close() --> true
--- pipe:close() --> true
--- ```
---@field close fun(self: std.fs.fifo): true closes the pipe

--- Makes a named pipe (a FIFO) at `p`.
---
--- `mode` is an octal string such as `"600"` (default `"600"`).
---
--- # Examples
---
--- ```lua
--- assert(fs.mkfifo("jobs.fifo", "600"))
--- fs.stat("jobs.fifo").type --> "fifo"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `exists`: `p` exists.
--- - `not_found`: a directory of `p` does not exist.
--- - `permission`: the directory of `p` cannot be written.
---@param p string the path of the new pipe
---@param mode? string|integer the permissions; `"600"` by default
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.mkfifo(p, mode)
  check_string(1, "mkfifo", p)
  return core.mkfifo(p, parse_mode("fs.mkfifo", mode or "600"), "fs.mkfifo")
end

--- Opens a named pipe for reading and writing without blocking.
---
--- # Examples
---
--- ```lua
--- assert(fs.mkfifo("open.fifo"))
--- local pipe = assert(fs.fifo("open.fifo"))
--- pipe:write("ping") --> 4
--- pipe:read(4) --> "ping"
--- pipe:close()
--- ```
---
--- A file that is not a pipe is `invalid`:
---
--- ```lua
--- # assert(fs.write("plain.txt", ""))
--- local pipe, message, code = fs.fifo("plain.txt")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `p` does not exist.
--- - `invalid`: `p` is not a named pipe.
--- - `permission`: `p` cannot be opened for both ways.
---@param p string the pipe to open
---@return std.fs.fifo? pipe the pipe
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.fifo(p)
  check_string(1, "fifo", p)
  return core.fifo_open(p, "fs.fifo")
end

--- Returns an iterator over the lines of a file, without their `\n`.
---
--- A last line without `\n` is included. The file is closed when the iterator
--- returns `nil`, at the end.
---
--- # Examples
---
--- ```lua
--- # assert(fs.write("data.csv", "a,b\n1,2\n"))
--- local rows = {}
--- for line in assert(fs.lines("data.csv")) do rows[#rows + 1] = line end
--- rows --> {"a,b", "1,2"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`, as [`open`] does for reading:
---
--- - `not_found`: `p` does not exist.
--- - `is_dir`: `p` is a directory.
--- - `permission`: `p` cannot be read.
---@param p string the file to read
---@return (fun(): string?)? lines the iterator, which returns `nil` at the end
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function fs.lines(p)
  check_string(1, "lines", p)
  local file, err, code = core.open(p, "r", nil, false, "fs.lines")
  if not file then
    return nil, err, code
  end
  local next_line = file:lines()
  return function()
    local line = next_line()
    if line == nil then
      file:close()
    end
    return line
  end
end

--- The standard input. Read it with the read methods of [`std.fs.file`].
---@type std.fs.file
fs.stdin = core.stream(0)
--- The standard output. It writes through the same stream as `print` and `io.write`, so their output keeps the program's order.
---@type std.fs.file
fs.stdout = core.stream(1)
--- The standard error. It is not buffered, so its text appears at once.
---@type std.fs.file
fs.stderr = core.stream(2)

return fs
