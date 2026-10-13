-- @std.archive's extraction (docs/specs/std-archive.md, "Extraction is
-- fail-closed"): the entries of a reader (tar's or zip's) written under a
-- destination they cannot leave. Names are normalized before `strip`;
-- files go through a temporary created exclusively and renamed over their
-- name (never written through a link); symlinks are made last and checked
-- against every link of the archive; hard links only reach regular files
-- this run wrote; directories get their modes and times at the end.
-- Internal.

local fs = require("@std.fs")

local M = {}

local MAX = 1024 * 1024 * 1024
-- Symlinks wait for the end of the run: their targets, at most this much.
local LINK_BYTES = 64 * 1024 * 1024
-- The prefix of the temporaries files go through (short: a long name
-- would pass NAME_MAX with its prefix).
local TEMP = ".archive-"

M.OPTIONS = {strip = true, filter = true, overwrite = true, links = true, skip_unsafe = true, max = true,
             entries = true}

-- Unsafe: a refusal the caller may skip (skip_unsafe).
local Unsafe = {}

local function unsafe(reason) return setmetatable({reason = reason}, Unsafe) end

-- The components of `name`, normalized (empty and "." dropped), or nil and
-- why it is unsafe. `dos`: backslashes are separators (zips made on DOS).
local function components(name, dos)
    if dos then name = name:gsub("\\", "/") end
    if name:find("%z") then return nil, "a NUL in its name" end
    if name:sub(1, 1) == "/" then return nil, "an absolute name" end
    local parts = {}
    for part in name:gmatch("[^/]+") do
        if part == ".." then return nil, "a '..' in its name" end
        if part ~= "." then parts[#parts + 1] = part end
    end
    return parts
end

local function stripped(parts, strip)
    if strip == 0 then return parts end
    local out = {}
    for i = strip + 1, #parts do out[#out + 1] = parts[i] end
    return out
end

local function inside(root, p)
    return root == "/" or p == root or p:sub(1, #root + 1) == root .. "/"
end

local function join(root, rel)
    if rel == "" then return root end
    if root == "/" then return "/" .. rel end
    return root .. "/" .. rel
end

---Checks extraction options (raising, at the caller's caller): the table.
---@param opts any
---@param api string
---@return table
function M.check(opts, api)
    if opts == nil then return {} end
    local function bad(message) error(("bad argument to '%s' (%s)"):format(api, message), 4) end
    if type(opts) ~= "table" then bad("options: a table expected") end
    for key in pairs(opts) do
        if not M.OPTIONS[key] then bad(("unknown option '%s'"):format(tostring(key))) end
    end
    local strip = opts.strip
    if strip ~= nil and (type(strip) ~= "number" or strip < 0 or strip % 1 ~= 0) then
        bad("strip: a non-negative integer expected")
    end
    if opts.filter ~= nil and type(opts.filter) ~= "function" then bad("filter: a function expected") end
    if opts.links ~= nil and opts.links ~= "inside" and opts.links ~= "any" and opts.links ~= false then
        bad("links: \"inside\", \"any\" or false expected")
    end
    for _, key in ipairs({"max", "entries"}) do
        local v = opts[key]
        if v ~= nil and v ~= false and (type(v) ~= "number" or v < 1 or v % 1 ~= 0) then
            bad(key .. ": a positive integer or false expected")
        end
    end
    return opts
end

---Extracts the entries `reader:next()` gives into `dir`. `api` prefixes
---messages ("archive.tar.extract"). A report, or nil, message, code.
---@param reader table
---@param dir string
---@param opts table checked against M.OPTIONS by the caller
---@param api string
---@return table|nil report
---@return string? message
---@return string? code
function M.extract(reader, dir, opts, api)
    local strip = opts.strip or 0
    local links = opts.links
    if links == nil then links = "inside" end
    local max = opts.max
    if max == nil then max = MAX elseif max == false then max = nil end
    local report = {entries = 0, bytes = 0, skipped = {}}

    local function fail(name, message, code)
        if name then message = ("%q: %s"):format(name, message) end
        return nil, ("%s: %s"):format(api, message), code
    end

    local ok, message, code = fs.mkdir(dir, {parents = true})
    if not ok and code ~= "exists" then return nil, message, code end
    local root
    root, message, code = fs.realpath(dir)
    if not root then return nil, message, code end

    local kinds = {}         -- normalized name -> "file", "dir", "link", "hardlink" written in this run
    local filtered = {}      -- names `filter` or `strip` left out
    local link_names = {}    -- every symlink of the archive met so far, by normalized name
    local pending = {}       -- symlinks to make at the end, in order
    local dirs = {}          -- directories to give their mode and time at the end
    local made_dirs = {}     -- directories this run created -> their record in dirs
    local link_bytes = 0     -- what the pending links' targets hold

    local function skip(name, reason)
        report.skipped[#report.skipped + 1] = {name = name, reason = reason}
    end

    -- Every directory on the way to `parts` (all but the last) exists, is a
    -- directory, and its real path stays inside: the parent's path, or an
    -- Unsafe, or nil, message, code.
    local function parent_of(parts)
        local rel = ""
        for i = 1, #parts - 1 do
            rel = rel == "" and parts[i] or rel .. "/" .. parts[i]
            if link_names[rel] then return unsafe(("goes through %q, a link of the archive"):format(rel)) end
            local p = join(root, rel)
            local info = fs.lstat(p)
            if info and info.type == "link" then
                -- a link already on disk: only into the destination, checked
                -- before anything is made through it
                local real = fs.realpath(p)
                if not real or not inside(root, real) then return unsafe(("%q leads outside"):format(rel)) end
                info = fs.stat(p)
            end
            if not info then
                local made, m, c = fs.mkdir(p, {mode = "700"})
                if not made then return nil, m, c end
                local record = {path = p, depth = i, mode = 493}
                dirs[#dirs + 1] = record
                made_dirs[rel] = record
                kinds[rel] = "dir"
            elseif info.type ~= "dir" then
                return nil, ("%q: not a directory"):format(rel), "not_dir"
            end
        end
        local parent = join(root, table.concat(parts, "/", 1, #parts - 1))
        local real, m, c = fs.realpath(parent)
        if not real then return nil, m, c end
        if not inside(root, real) then return unsafe("a directory on its way leads outside") end
        return parent
    end

    -- Makes room for `rel` at `p`: true, or nil, message, code. A directory
    -- is never removed; something that existed before the run only with
    -- `overwrite`.
    local function room(rel, p)
        local info = fs.lstat(p)
        if not info then return true end
        if info.type == "dir" then return fail(rel, "a directory is there", "exists") end
        if not kinds[rel] and not opts.overwrite then return fail(rel, "already exists", "exists") end
        local removed, m, c = fs.remove(p)
        if not removed then return nil, m, c end
        return true
    end

    -- The permission bits kept: no setuid, setgid or sticky, no write for
    -- group and others (& 0755).
    local function safe_mode(entry)
        local mode = tonumber(entry.mode, 8) % 512
        local kept = 0
        for _, bit in ipairs({256, 128, 64, 32, 8, 4, 1}) do
            if math.floor(mode / bit) % 2 == 1 then kept = kept + bit end
        end
        return ("%03o"):format(kept)
    end

    local function write_file(entry, rel, parts)
        local parent, m, c = parent_of(parts)
        if not parent then return nil, m, c end
        if getmetatable(parent) == Unsafe then return parent end
        local p = join(root, rel)
        if max and entry.size > max - report.bytes then
            return fail(rel, ("%d bytes, past what is left of max"):format(entry.size), "too_long")
        end
        local temp
        temp, m, c = fs.temp_file({dir = parent, prefix = TEMP})
        if not temp then return nil, m, c end
        local file
        file, m, c = fs.open(temp, "w")
        if not file then
            fs.remove(temp)
            return nil, m, c
        end
        local written = 0
        while true do
            local piece, pm, pc = entry:read(65536)
            if not piece then
                if pm then m, c = pm, pc end
                break
            end
            written = written + #piece
            if max and written > max - report.bytes then
                m, c = select(2, fail(rel, "past max", "too_long"))
                break
            end
            local wrote, wm, wc = file:write(piece)
            if not wrote then
                m, c = wm, wc
                break
            end
        end
        local closed, cm, cc = file:close()
        if not closed and not m then m, c = cm, cc end
        if not m then
            local done
            done, m, c = fs.chmod(temp, safe_mode(entry))
            if done then done, m, c = fs.touch(temp, {mtime = entry.mtime}) end
            if done then done, m, c = room(rel, p) end
            if done then done, m, c = fs.rename(temp, p) end
            if done then m = nil end
        end
        if m then
            fs.remove(temp)
            return nil, m, c
        end
        kinds[rel] = "file"
        link_names[rel] = nil
        report.bytes = report.bytes + written
        return true
    end

    local function make_dir(entry, rel, parts)
        local parent, m, c = parent_of(parts)
        if not parent then return nil, m, c end
        if getmetatable(parent) == Unsafe then return parent end
        local p = join(root, rel)
        local info = fs.lstat(p)
        link_names[rel] = nil              -- (a later entry wins over a link)
        if info and info.type == "dir" then
            local record = made_dirs[rel]
            if record then record.mode, record.mtime = tonumber(safe_mode(entry), 8), entry.mtime end
            return true
        end
        if info then
            local ok2
            ok2, m, c = room(rel, p)
            if not ok2 then return nil, m, c end
        end
        local made
        made, m, c = fs.mkdir(p, {mode = "700"})
        if not made then return nil, m, c end
        local record = {path = p, depth = #parts, mode = tonumber(safe_mode(entry), 8), mtime = entry.mtime}
        dirs[#dirs + 1] = record
        made_dirs[rel] = record
        kinds[rel] = "dir"
        return true
    end

    local function hard_link(entry, rel, parts)
        local target, why = components(entry.link or "", false)
        if not target then return unsafe("a hard link with " .. why) end
        if #target <= strip then
            skip(rel, "a hard link to something left out")
            return true
        end
        local trel = table.concat(stripped(target, strip), "/")
        if filtered[trel] then
            skip(rel, "a hard link to something left out")
            return true
        end
        if kinds[trel] ~= "file" then return unsafe(("a hard link to %q, not a file extracted here"):format(trel)) end
        local tp = join(root, trel)
        local info = fs.lstat(tp)
        if not info or info.type ~= "file" then return unsafe(("a hard link to %q, no longer a file"):format(trel)) end
        local parent, m, c = parent_of(parts)
        if not parent then return nil, m, c end
        if getmetatable(parent) == Unsafe then return parent end
        local p = join(root, rel)
        local made
        made, m, c = room(rel, p)
        if not made then return nil, m, c end
        made, m, c = fs.link(tp, p)
        if not made then return nil, m, c end
        kinds[rel] = "file"
        link_names[rel] = nil
        return true
    end

    -- Whether `link`'s target, from the directory `parts` (the link's own
    -- name dropped), stays inside: nil, or why not.
    local function link_escapes(parts, target)
        if target:find("%z") then return "a NUL in its target" end
        if target:sub(1, 1) == "/" then return "an absolute target" end
        local stack = {}
        for i = 1, #parts - 1 do stack[i] = parts[i] end
        for part in target:gmatch("[^/]+") do
            if part == ".." then
                if #stack == 0 then return "a target outside" end
                local here = table.concat(stack, "/")
                if link_names[here] then return ("a '..' after %q, a link"):format(here) end
                local info = fs.lstat(join(root, here))
                if info and info.type == "link" then return ("a '..' after %q, a link"):format(here) end
                stack[#stack] = nil
            elseif part ~= "." then
                stack[#stack + 1] = part
                local here = table.concat(stack, "/")
                if not link_names[here] then
                    local info = fs.lstat(join(root, here))
                    if info and info.type == "link" then
                        local real = fs.realpath(join(root, here))
                        if not real or not inside(root, real) then return ("%q leads outside"):format(here) end
                    end
                end
            end
        end
        return nil
    end

    local function refuse(rel, u)
        if opts.skip_unsafe then
            skip(rel, u.reason)
            return true
        end
        return fail(rel, u.reason, "unsafe")
    end

    while true do
        local entry, m, c = reader:next()
        if not entry then
            if m then return nil, m, c end
            break
        end
        local parts, why = components(entry.name, entry._os == 0 or entry._os == 10)
        local rel = parts and table.concat(stripped(parts, strip), "/")
        local result, rm, rc
        if not parts then
            result = unsafe(why)
            rel = entry.name
        elseif rel == "" then
            if parts and #parts > 0 then filtered[table.concat(parts, "/")] = true end
            result = true
        else
            local sparts = stripped(parts, strip)
            local view = {name = rel .. (entry.kind == "dir" and "/" or ""), kind = entry.kind, size = entry.size,
                          mode = entry.mode, mtime = entry.mtime, link = entry.link}
            if opts.filter and not opts.filter(view) then
                filtered[rel] = true
                result = true
            elseif entry.kind == "other" then
                skip(rel, "a device or a FIFO")
                result = true
            elseif entry.kind == "dir" then
                result, rm, rc = make_dir(entry, rel, sparts)
                if result == true then report.entries = report.entries + 1 end
            elseif entry.kind == "file" then
                result, rm, rc = write_file(entry, rel, sparts)
                if result == true then report.entries = report.entries + 1 end
            elseif entry.kind == "hardlink" then
                result, rm, rc = hard_link(entry, rel, sparts)
                if result == true and kinds[rel] then report.entries = report.entries + 1 end
            elseif entry.kind == "symlink" then
                if links == false then
                    skip(rel, "a link")
                    result = true
                else
                    local target = entry.link
                    local parent, pm, pc
                    if not target then
                        local failure = rawget(entry, "_link_err") or {("%s: %q: a link without a target"):format(api, rel), "invalid"}
                        parent, pm, pc = nil, failure[1], failure[2]
                    else
                        link_bytes = link_bytes + #target
                        if link_bytes > LINK_BYTES then
                            parent, pm, pc = fail(rel, "link targets past 64 MiB in all", "too_long")
                        else
                            parent, pm, pc = parent_of(sparts)
                        end
                    end
                    if not parent then
                        result, rm, rc = nil, pm, pc
                    elseif getmetatable(parent) == Unsafe then
                        result = parent
                    else
                        link_names[rel] = true
                        pending[#pending + 1] = {rel = rel, parts = sparts, target = target, mtime = entry.mtime}
                        result = true
                    end
                end
            end
        end
        if result == nil then return nil, rm, rc end
        if getmetatable(result) == Unsafe then
            local ok2, um, uc = refuse(rel, result)
            if not ok2 then return nil, um, uc end
        end
    end

    -- Links last, each checked against every link of the archive.
    for _, l in ipairs(pending) do
        if link_names[l.rel] then         -- (a later entry of the same name replaced it)
            local why = links == "inside" and link_escapes(l.parts, l.target) or nil
            if why then
                local ok2, um, uc = refuse(l.rel, unsafe(why))
                if not ok2 then return nil, um, uc end
            else
                local p = join(root, l.rel)
                local made, m, c = room(l.rel, p)
                if not made then return nil, m, c end
                made, m, c = fs.symlink(l.target, p)
                if not made then return nil, m, c end
                kinds[l.rel] = "link"
                report.entries = report.entries + 1
            end
        end
    end

    -- Directories' modes and times, deepest first.
    table.sort(dirs, function(a, b) return a.depth > b.depth end)
    for _, d in ipairs(dirs) do
        local info = fs.lstat(d.path)
        if info and info.type == "dir" then
            local done, m, c = fs.chmod(d.path, ("%03o"):format(d.mode))
            if done and d.mtime then done, m, c = fs.touch(d.path, {mtime = d.mtime}) end
            if not done then return nil, m, c end
        end
    end
    return report
end

---The entries of a reader as plain tables, or nil, message, code.
function M.list(reader)
    local out = {}
    while true do
        local entry, message, code = reader:next()
        if not entry then
            if message then return nil, message, code end
            return out
        end
        out[#out + 1] = {name = entry.name, kind = entry.kind, size = entry.size, mode = entry.mode,
                         mtime = entry.mtime, link = entry.link}
    end
end

return M
