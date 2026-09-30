-- @std.fs: files and directories (docs/specs/std-fs.md). A mixed module:
-- this file is the API and its annotations; the system calls are in the
-- native core (src/std/fs/native.c, @std.fs.native).
--
-- Functions that can fail return `nil, message, code`
-- (docs/specs/std-conventions.md); wrong arguments raise.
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

--- Reads a whole file.
---
--- ```lua
--- local text, err, code = fs.read("config.toml")
--- if code == "not_found" then text = "" end
--- ```
---@param path string
---@return string? contents
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.read(path)
    check_string(1, "read", path)
    return core.read(path, "fs.read")
end

local WRITE_OPTIONS = {parents = true, mode = true, atomic = true}
local APPEND_OPTIONS = {parents = true, mode = true}

--- Writes `data` to a file, creating it or truncating it.
---
--- Options: `parents` creates missing directories; `mode` (`"600"`) sets
--- the permissions of a new file (an existing one keeps its mode);
--- `atomic` writes a temporary file, flushes it to disk and renames it over
--- `path`, so readers never see a partial file.
---
--- ```lua
--- assert(fs.write("out/report.txt", text, {parents = true, atomic = true}))
--- ```
---@param path string
---@param data string
---@param opts? {parents?: boolean, mode?: string|integer, atomic?: boolean}
---@return true? ok
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.write(path, data, opts)
    check_string(1, "write", path)
    check_string(2, "write", data)
    opts = check_options(3, "fs.write", opts, WRITE_OPTIONS)
    local mode = parse_mode("fs.write", opts.mode)
    return core.write(path, data, false, mode, opts.atomic, opts.parents, "fs.write")
end

--- Appends `data` to a file, creating it if missing.
---
--- ```lua
--- assert(fs.append("app.log", "started\n"))
--- ```
---@param path string
---@param data string
---@param opts? {parents?: boolean, mode?: string|integer}
---@return true? ok
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.append(path, data, opts)
    check_string(1, "append", path)
    check_string(2, "append", data)
    opts = check_options(3, "fs.append", opts, APPEND_OPTIONS)
    local mode = parse_mode("fs.append", opts.mode)
    return core.write(path, data, true, mode, false, opts.parents, "fs.append")
end

---@class std.fs.stat
---@field type "file"|"dir"|"link"|"fifo"|"socket"|"char"|"block"
---@field size integer bytes
---@field mode string permission bits in octal: "644", or "4755" with setuid/setgid/sticky
---@field mtime number modification time, seconds since the epoch
---@field atime number access time
---@field ctime number status change time
---@field uid integer
---@field gid integer
---@field inode integer
---@field device integer
---@field links integer

--- Metadata of a file, following symbolic links.
---
--- ```lua
--- local info = assert(fs.stat("main.lua"))
--- print(info.type, info.size, info.mode)  --> file  812  644
--- ```
---@param p string
---@return std.fs.stat? info
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.stat(p)
    check_string(1, "stat", p)
    return core.stat(p, true, "fs.stat")
end

--- Like `fs.stat`, but a symbolic link describes itself (`type = "link"`).
---@param p string
---@return std.fs.stat? info
---@return string? err
---@return string? code
function fs.lstat(p)
    check_string(1, "lstat", p)
    return core.stat(p, false, "fs.lstat")
end

--- Whether `p` exists (following links: a broken link does not). Never fails.
---
--- ```lua
--- if not fs.exists("config.toml") then ... end
--- ```
---@param p string
---@return boolean
function fs.exists(p)
    check_string(1, "exists", p)
    return core.stat(p, true, "fs.exists") ~= nil
end

--- Whether `p` is a regular file (following links). Never fails.
---@param p string
---@return boolean
function fs.is_file(p)
    check_string(1, "is_file", p)
    local info = core.stat(p, true, "fs.is_file")
    return info ~= nil and info.type == "file"
end

--- Whether `p` is a directory (following links). Never fails.
---@param p string
---@return boolean
function fs.is_dir(p)
    check_string(1, "is_dir", p)
    local info = core.stat(p, true, "fs.is_dir")
    return info ~= nil and info.type == "dir"
end

--- The names in a directory, sorted bytewise, without `.` and `..`.
---
--- ```lua
--- for _, name in ipairs(assert(fs.list("src"))) do print(name) end
--- ```
---@param dir string
---@return string[]? names
---@return string? err
---@return string? code
function fs.list(dir)
    check_string(1, "list", dir)
    return core.list(dir, "fs.list")
end

local MKDIR_OPTIONS = {parents = true, mode = true}

--- Creates a directory. `parents` creates the missing ancestors and
--- accepts an existing directory (like `mkdir -p`); `mode` is applied
--- exactly to the directories created (default 777 minus the umask).
---
--- ```lua
--- assert(fs.mkdir("build/cache", {parents = true}))
--- ```
---@param p string
---@param opts? {parents?: boolean, mode?: string|integer}
---@return true? ok
---@return string? err
---@return string? code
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

local REMOVE_OPTIONS = {recursive = true}

--- Removes a file, a link (never its target) or an empty directory.
--- `recursive` removes a whole tree and accepts a missing path (like
--- `rm -rf`); it refuses `/`, `.` and `..`.
---
--- ```lua
--- assert(fs.remove("dist", {recursive = true}))
--- ```
---@param p string
---@param opts? {recursive?: boolean}
---@return true? ok
---@return string? err
---@return string? code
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

--- Renames (moves) `from` to `to`, replacing an existing file. Atomic
--- within a file system; across file systems the code is `cross_device`.
---
--- ```lua
--- assert(fs.rename("report.tmp", "report.txt"))
--- ```
---@param from string
---@param to string
---@return true? ok
---@return string? err
---@return string? code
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

local COPY_OPTIONS = {recursive = true, overwrite = true, preserve = true}

--- Copies a file, or a directory tree with `recursive` (links inside the
--- tree are copied as links). `to` must not exist unless `overwrite`.
--- `preserve` keeps modes and modification times.
---
--- ```lua
--- assert(fs.copy("assets", "dist/assets", {recursive = true}))
--- ```
---@param from string
---@param to string
---@param opts? {recursive?: boolean, overwrite?: boolean, preserve?: boolean}
---@return true? ok
---@return string? err
---@return string? code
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

--- Creates a symbolic link `link` that points to `target` (stored as given).
---
--- ```lua
--- assert(fs.symlink("app-1.2.0", "app"))
--- ```
---@param target string
---@param link string
---@return true? ok
---@return string? err
---@return string? code
function fs.symlink(target, link)
    check_string(1, "symlink", target)
    check_string(2, "symlink", link)
    return core.symlink(target, link, "fs.symlink")
end

--- The target a symbolic link stores (`invalid` if `link` is not one).
---@param link string
---@return string? target
---@return string? err
---@return string? code
function fs.readlink(link)
    check_string(1, "readlink", link)
    return core.readlink(link, "fs.readlink")
end

--- Creates a hard link `new` to the file `existing`.
---@param existing string
---@param new string
---@return true? ok
---@return string? err
---@return string? code
function fs.link(existing, new)
    check_string(1, "link", existing)
    check_string(2, "link", new)
    return core.link(existing, new, "fs.link")
end

--- Sets the permissions of `p`: an octal string (`"755"`) or an integer.
---
--- ```lua
--- assert(fs.chmod("deploy.sh", "755"))
--- ```
---@param p string
---@param mode string|integer
---@return true? ok
---@return string? err
---@return string? code
function fs.chmod(p, mode)
    check_string(1, "chmod", p)
    if mode == nil then
        arg_error(2, "chmod", "string or integer", mode)
    end
    return core.chmod(p, parse_mode("fs.chmod", mode), "fs.chmod")
end

local TOUCH_OPTIONS = {mtime = true}

--- Creates an empty file if missing, and sets its access and modification
--- times to `opts.mtime` (seconds since the epoch; default now).
---
--- ```lua
--- assert(fs.touch("build/.stamp"))
--- ```
---@param p string
---@param opts? {mtime?: number}
---@return true? ok
---@return string? err
---@return string? code
function fs.touch(p, opts)
    check_string(1, "touch", p)
    opts = check_options(2, "fs.touch", opts, TOUCH_OPTIONS)
    if opts.mtime ~= nil and type(opts.mtime) ~= "number" then
        error("fs.touch: mtime must be a number of seconds", 2)
    end
    return core.touch(p, opts.mtime, "fs.touch")
end

--- `p` joined to the current directory and normalized; links are not
--- resolved and nothing needs to exist.
---
--- ```lua
--- fs.absolute("src/../main.lua")  --> "/home/me/app/main.lua"
--- ```
---@param p string
---@return string? absolute
---@return string? err only if the current directory cannot be read
---@return string? code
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

--- The canonical absolute path: links resolved; `p` must exist.
---@param p string
---@return string? real
---@return string? err
---@return string? code
function fs.realpath(p)
    check_string(1, "realpath", p)
    return core.realpath(p, "fs.realpath")
end

local TEMP_OPTIONS = {dir = true, prefix = true, suffix = true}

local function temp(func, opts, is_dir)
    opts = check_options(1, func, opts, TEMP_OPTIONS)
    for _, key in ipairs({"dir", "prefix", "suffix"}) do
        if opts[key] ~= nil and type(opts[key]) ~= "string" then
            error(("%s: %s must be a string"):format(func, key), 3)
        end
    end
    local dir = opts.dir or os.getenv("TMPDIR")
    if not dir or dir == "" then
        dir = "/tmp"
    end
    return core.temp(dir, opts.prefix or "", opts.suffix or "", is_dir, func)
end

--- Creates a new empty file with mode 600 and returns its path:
--- `<dir>/<prefix><random><suffix>`, `dir` defaulting to `$TMPDIR` or
--- `/tmp`. Removing it is up to the caller.
---
--- ```lua
--- local file = assert(fs.temp_file({suffix = ".json"}))
--- ```
---@param opts? {dir?: string, prefix?: string, suffix?: string}
---@return string? path
---@return string? err
---@return string? code
function fs.temp_file(opts)
    return temp("fs.temp_file", opts, false)
end

--- Creates a new directory with mode 700 and returns its path (same
--- options as `fs.temp_file`).
---
--- ```lua
--- local dir = assert(fs.temp_dir({prefix = "build-"}))
--- ```
---@param opts? {dir?: string, prefix?: string, suffix?: string}
---@return string? path
---@return string? err
---@return string? code
function fs.temp_dir(opts)
    return temp("fs.temp_dir", opts, true)
end

---@class std.fs.entry An entry of `fs.walk`.
---@field name string
---@field path string the walked directory joined with the entry's relative path
---@field type "file"|"dir"|"link"|"fifo"|"socket"|"char"|"block"
---@field size integer
---@field depth integer 1 for the entries of the walked directory
---@field err string? set when the entry could not be read or descended into
---@field code string? the code of `err`
local Entry = {}
Entry.__index = Entry

-- Internal state of yielded directory entries: children to descend into
-- and the ids of their ancestors (cycle detection). Weak, so entries the
-- caller keeps do not keep the state alive.
local pending = setmetatable({}, {__mode = "k"})
local skipped = setmetatable({}, {__mode = "k"})

--- Called on a directory entry before the next iteration: the walk does
--- not descend into it.
function Entry:skip()
    skipped[self] = true
end

local WALK_OPTIONS = {hidden = true, max_depth = true, follow = true}

--- Walks the tree under `dir` (not `dir` itself), depth first, each
--- directory's entries sorted by name. Options: `hidden = false` skips
--- names starting with `.`; `max_depth` (1 = only `dir`'s entries);
--- `follow` descends into linked directories (a cycle is reported with
--- code `loop`). A directory that cannot be read is yielded with `err` and
--- `code`, and the walk goes on.
---
--- ```lua
--- for entry in fs.walk("src") do
---     if entry.name == ".git" then entry:skip() end
---     if entry.type == "file" then print(entry.path, entry.size) end
--- end
--- ```
---@param dir string
---@param opts? {hidden?: boolean, max_depth?: integer, follow?: boolean}
---@return fun(): std.fs.entry?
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
        frames[1] = {path = dir, names = names, index = 0, depth = 0,
                     ancestors = {[root.device .. ":" .. root.inode] = true}}
    else
        failed = setmetatable({name = path.basename(dir), path = dir, depth = 0, err = err, code = code}, Entry)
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
                frames[#frames + 1] = {path = last.path, names = state.children, index = 0,
                                       depth = last.depth, ancestors = state.ancestors}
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
                local entry = setmetatable({name = name, path = p, depth = frame.depth + 1}, Entry)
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
                    local id = info.device .. ":" .. info.inode
                    if frame.ancestors[id] then
                        entry.err = ("fs.walk: %s: a link to one of its own ancestors"):format(p)
                        entry.code = "loop"
                    else
                        local children, list_err, list_code = core.list(p, "fs.walk")
                        if children then
                            pending[entry] = {children = children,
                                              ancestors = setmetatable({[id] = true}, {__index = frame.ancestors})}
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

-- A glob component is valid when its brackets close, a backslash escapes
-- something and `**` stands alone.
local function valid_component(c)
    if c:find("**", 1, true) and c ~= "**" then
        return false
    end
    local i = 1
    while i <= #c do
        local ch = c:sub(i, i)
        if ch == "\\" then
            if i == #c then
                return false
            end
            i = i + 2
        elseif ch == "[" then
            local j = i + 1
            if c:sub(j, j) == "!" or c:sub(j, j) == "^" then
                j = j + 1
            end
            if c:sub(j, j) == "]" then
                j = j + 1
            end
            local close = c:find("]", j, true)
            if not close then
                return false
            end
            i = close + 1
        else
            i = i + 1
        end
    end
    return true
end

local GLOB_OPTIONS = {hidden = true, ignore_errors = true}

--- The paths matching `pattern`, sorted bytewise. Components are
--- `fnmatch` patterns (`*`, `?`, `[...]`); `**` alone matches zero or more
--- directories, and everything below when it is the last component. Names
--- starting with `.` match only a component that starts with `.`, unless
--- `hidden`. No match is an empty list. A directory that cannot be read
--- is an error, or skipped with `ignore_errors`.
---
--- ```lua
--- for _, file in ipairs(assert(fs.glob("tests/**/*_test.lua"))) do print(file) end
--- ```
---@param pattern string
---@param opts? {hidden?: boolean, ignore_errors?: boolean}
---@return string[]? paths
---@return string? err
---@return string? code
function fs.glob(pattern, opts)
    check_string(1, "glob", pattern)
    opts = check_options(2, "fs.glob", opts, GLOB_OPTIONS)
    local components = {}
    for c in pattern:gmatch("[^/]+") do
        if not valid_component(c) then
            return nil, ("fs.glob: invalid pattern %q"):format(pattern), "invalid"
        end
        components[#components + 1] = c
    end
    if pattern == "" then
        return nil, "fs.glob: empty pattern", "invalid"
    end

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

    local bases = {pattern:sub(1, 1) == "/" and "/" or ""}
    for i, component in ipairs(components) do
        local is_last = i == #components
        local found = {}
        if component == "**" then
            for _, base in ipairs(bases) do
                if not is_last then
                    found[#found + 1] = base
                end
                local stack = {base}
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

    local results, seen = {}, {}
    for _, p in ipairs(bases) do
        if p ~= "" and not seen[p] and core.stat(p, false, "fs.glob") then
            seen[p] = true
            results[#results + 1] = p
        end
    end
    return core.sort(results)
end

---@class std.fs.file An open file (`fs.open`) or a standard stream.
---@field path string the path it was opened with, or "<stdin>", "<stdout>", "<stderr>"
---@field read fun(self: std.fs.file, n: integer): string?, string?, string? up to n bytes; nil at the end
---@field read_line fun(self: std.fs.file): string?, string?, string? the next line without "\n"; nil at the end
---@field read_all fun(self: std.fs.file): string?, string?, string? the rest ("" at the end)
---@field lines fun(self: std.fs.file): fun(): string? the remaining lines (raises on a read error)
---@field write fun(self: std.fs.file, ...: string|number): true?, string?, string?
---@field seek fun(self: std.fs.file, offset?: integer, whence?: "set"|"current"|"end"): integer?, string?, string?
---@field flush fun(self: std.fs.file): true?, string?, string?
---@field sync fun(self: std.fs.file): true?, string?, string? once the data is on disk
---@field stat fun(self: std.fs.file): std.fs.stat?, string?, string?
---@field close fun(self: std.fs.file): true?, string?, string? closing twice is fine

local HOW = {r = true, w = true, a = true, rw = true, x = true}
local OPEN_OPTIONS = {mode = true, parents = true}

--- Opens a file. `how`: `"r"` read (default), `"w"` write (create or
--- truncate), `"a"` append (create if missing), `"rw"` read and write an
--- existing file, `"x"` write a new file only (`exists` otherwise).
--- Options: `mode` for a created file (exact), `parents`.
---
--- ```lua
--- local log = assert(fs.open("app.log", "a"))
--- log:write("started at ", os.time(), "\n")
--- log:close()
--- ```
---@param p string
---@param how? "r"|"w"|"a"|"rw"|"x"
---@param opts? {mode?: string|integer, parents?: boolean}
---@return std.fs.file? file
---@return string? err
---@return string? code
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

--- An iterator over the lines of a file (without "\n"; a last line
--- without one is included). The file closes at the end.
---
--- ```lua
--- for line in assert(fs.lines("data.csv")) do print(line) end
--- ```
---@param p string
---@return (fun(): string?)? lines
---@return string? err
---@return string? code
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

--- The standard streams, sharing C's buffers with `print` and `io`.
---@type std.fs.file
fs.stdin = core.stream(0)
---@type std.fs.file
fs.stdout = core.stream(1)
---@type std.fs.file
fs.stderr = core.stream(2)

return fs
