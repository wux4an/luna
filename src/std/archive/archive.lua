-- @std.archive: tar and zip together (docs/specs/std-archive.md). The
-- format of an archive to read comes from its content, of one to write
-- from its extension; each format is a module of its own,
-- @std.archive.tar and @std.archive.zip, for programs that need only one.
local fs = require("@std.fs")
local path = require("@std.path")
local tar = require("@std.archive.tar")
local zip = require("@std.archive.zip")

---@class std.archive
local archive = {}

---@class std.archive.extract_options
---@field strip? integer leading components removed from each normalized name
---@field filter? fun(entry: std.archive.entry): boolean what is extracted
---@field overwrite? boolean replace files that existed before the run (never through a link)
---@field links? "inside"|"any"|false links must stay inside (default), may point anywhere, or are skipped
---@field skip_unsafe? boolean skip refused entries (listed in the report) instead of stopping
---@field max? integer|false bytes it may read and write (1 GiB)
---@field entries? integer|false headers it may read (100 000)

---@class std.archive.report
---@field entries integer entries extracted
---@field bytes integer bytes written
---@field skipped {name: string, reason: string}[] entries left out (devices, links with links = false, refused ones with skip_unsafe)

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
        if type(p) ~= "string" then error(("bad argument #1 to 'archive.%s' (string expected, got %s)"):format(func, type(p)), 2) end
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

---A reader of the archive at `path` (tar, compressed or not, or zip: from
---its content), or `nil, message, code`.
---
---```lua
---local r = assert(archive.open("pkg.zip"))
---for entry in r:entries() do print(entry.name) end
---r:close()
---```
---@type fun(path: string, opts?: {max?: integer|false, entries?: integer|false}): (std.archive.tar.reader|std.archive.zip.reader|nil), string?, string?
archive.open = opener("open")

---Extracts the archive at `path` into `dir` (created if missing), safely:
---a report, or `nil, message, code` (`"unsafe"` for an entry it refuses).
---
---```lua
---local report = assert(archive.extract("release.tar.gz", "out", {strip = 1}))
---print(report.entries, report.bytes)
---```
---@type fun(path: string, dir: string, opts?: std.archive.extract_options): std.archive.report?, string?, string?
archive.extract = opener("extract")

---What the archive at `path` holds, as plain tables.
---
---```lua
---for _, e in ipairs(assert(archive.list("pkg.zip"))) do print(e.name, e.size) end
---```
---@type fun(path: string, opts?: {max?: integer|false, entries?: integer|false}): std.archive.entry[]?, string?, string?
archive.list = opener("list")

local FORMATS = {
    tar = {tar, "none"}, ["tar.gz"] = {tar, "gzip"}, ["tar.zst"] = {tar, "zstd"}, zip = {zip},
}

local function format_of(target, format)
    if format ~= nil then
        if not FORMATS[format] then
            error(("archive: format: \"tar\", \"tar.gz\", \"tar.zst\" or \"zip\" expected, got %s"):format(tostring(format)), 4)
        end
        return format
    end
    if type(target) == "string" then
        for ext, f in pairs({[".zip"] = "zip", [".tar"] = "tar", [".tar.gz"] = "tar.gz", [".tgz"] = "tar.gz",
                             [".tar.zst"] = "tar.zst", [".tzst"] = "tar.zst"}) do
            if target:sub(-#ext) == ext then return f end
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
    if f[1] == zip then return zip.writer(target, {level = opts.level}) end
    return tar.writer(target, {compression = f[2], level = opts.level})
end

---A writer to `target` (a path, any object with `write(data)`, or nothing
---for memory), its format from the path's extension or `opts.format`
---(`"tar"`, `"tar.gz"`, `"tar.zst"`, `"zip"`); `opts.level` the
---compression level. Writers have `add`, `add_file`, `add_dir`,
---`add_symlink`, `finish` and `close`.
---
---```lua
---local w = assert(archive.writer("out.tar.gz"))
---w:add("hello.txt", "Hello\n")
---assert(w:finish())
---```
---@param target? string|{write: fun(self: any, data: string): any}
---@param opts? {format?: "tar"|"tar.gz"|"tar.zst"|"zip", level?: integer}
---@return std.archive.tar.writer|std.archive.zip.writer|nil
---@return string? message
---@return string? code
function archive.writer(target, opts)
    return new_writer(target, opts)
end

local CREATE = {format = true, level = true, base = true, mtime = true, follow = true, filter = true}

---Writes an archive at `path` (its format from the extension or
---`opts.format`) holding `paths` (files, links and directories, walked in
---name order). Names are the paths relative to `opts.base` (the current
---directory); `opts.mtime` gives every entry one time (reproducible
---archives); `opts.follow` stores what links point to; `opts.filter(name)`
---says what goes in (a directory left out takes its contents along). The
---output is written to a temporary and renamed: a failure leaves nothing.
---
---```lua
---assert(archive.create("dist.zip", {"build"}, {base = "build", mtime = 0}))
---```
---@param out string
---@param paths string[]
---@param opts? {format?: string, level?: integer, base?: string, mtime?: number, follow?: boolean, filter?: fun(name: string): boolean}
---@return true|nil
---@return string? message
---@return string? code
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
    local w, message, code = new_writer(out, {format = opts.format, level = opts.level})
    if not w then return nil, message, code end
    -- Never the output itself, nor its temporary, however their paths are
    -- spelled: by device and inode.
    local function id_of(p)
        local info = fs.lstat(p)
        return info and (tostring(info.device) .. ":" .. tostring(info.inode))
    end
    local outputs = {}
    for _, p in ipairs({w.out.temp, out}) do
        local id = id_of(p)
        if id then outputs[id] = true end
    end
    local meta = {mtime = opts.mtime, follow = opts.follow}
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
                for entry in fs.walk(abs, {follow = opts.follow}) do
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
