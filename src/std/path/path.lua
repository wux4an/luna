-- @std.path: paths as strings, without touching the disk (docs/specs/
-- std-path.md). Go's path/filepath semantics (clean, join, rel) with
-- Node's rules for dot files and trailing slashes. `/` is the separator.

---@class std.path
local path = {}

--- The path separator: `"/"`.
path.separator = "/"

local function check(n, func, value)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- The components of a normalized path and whether it is absolute:
-- "/a/../b" -> {"b"}, true; "../x" -> {"..", "x"}, false; "." -> {}, false.
local function components(p)
    local absolute = p:sub(1, 1) == "/"
    local out = {}
    for part in p:gmatch("[^/]+") do
        if part == ".." then
            if #out > 0 and out[#out] ~= ".." then
                out[#out] = nil
            elseif not absolute then
                out[#out + 1] = ".."
            end -- ".." right after the root stays at the root
        elseif part ~= "." then
            out[#out + 1] = part
        end
    end
    return out, absolute
end

local function assemble(parts, absolute)
    local joined = table.concat(parts, "/")
    if absolute then
        return "/" .. joined
    end
    return joined == "" and "." or joined
end

--- Cleans a path lexically: collapses `//`, drops `.`, resolves `x/..`,
--- drops `..` right after the root and the trailing `/`. `""` is `"."`.
---
--- ```lua
--- path.normalize("./a//b/../c/")  --> "a/c"
--- path.normalize("/../x")         --> "/x"
--- ```
---@param p string
---@return string
function path.normalize(p)
    check(1, "normalize", p)
    return assemble(components(p))
end

--- Joins the parts with `/` and normalizes the result. Empty parts are
--- ignored; an absolute part does not reset the result.
---
--- ```lua
--- path.join("src", "lib", "../util.lua")  --> "src/util.lua"
--- path.join()                             --> "."
--- ```
---@param ... string
---@return string
function path.join(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        check(i, "join", part)
        if part ~= "" then
            parts[#parts + 1] = part
        end
    end
    if #parts == 0 then
        return "."
    end
    return path.normalize(table.concat(parts, "/"))
end

--- Splits after the last `/`: `dir .. base == p`.
---
--- ```lua
--- path.split("a/b")   --> "a/", "b"
--- path.split("b")     --> "", "b"
--- ```
---@param p string
---@return string dir
---@return string base
function path.split(p)
    check(1, "split", p)
    local dir = p:match("^(.*/)") or ""
    return dir, p:sub(#dir + 1)
end

--- The normalized components; the first is `"/"` for an absolute path.
---
--- ```lua
--- path.parts("/a/b")  --> {"/", "a", "b"}
--- path.parts(".")     --> {}
--- ```
---@param p string
---@return string[]
function path.parts(p)
    check(1, "parts", p)
    local parts, absolute = components(p)
    if absolute then
        table.insert(parts, 1, "/")
    end
    return parts
end

-- p without its trailing slashes; "/" for the root, "" for "".
local function trim(p)
    local trimmed = p:gsub("/+$", "")
    if trimmed == "" and p ~= "" then
        return "/"
    end
    return trimmed
end

--- The normalized directory of `p`: `"."` for a bare name, `"/"` for the
--- root. Trailing slashes are ignored.
---
--- ```lua
--- path.dirname("/srv/app/main.lua")  --> "/srv/app"
--- path.dirname("a/b/")               --> "a"
--- ```
---@param p string
---@return string
function path.dirname(p)
    check(1, "dirname", p)
    local trimmed = trim(p)
    if trimmed == "/" then
        return "/"
    end
    local dir = trimmed:match("^(.*)/")
    if not dir then
        return "."
    end
    if dir == "" then
        return "/"
    end
    return path.normalize(dir)
end

--- The last component: `"/"` for the root, `"."` for `""`. Trailing
--- slashes are ignored.
---
--- ```lua
--- path.basename("/srv/app/main.lua")  --> "main.lua"
--- path.basename("x/")                 --> "x"
--- ```
---@param p string
---@return string
function path.basename(p)
    check(1, "basename", p)
    if p == "" then
        return "."
    end
    local trimmed = trim(p)
    if trimmed == "/" then
        return "/"
    end
    return trimmed:match("([^/]*)$")
end

-- The extension of a basename; a leading dot is not one.
local function ext_of(base)
    if base == "." or base == ".." or base == "/" then
        return ""
    end
    local dot = base:match("^.*()%.")
    if not dot or dot == 1 then
        return ""
    end
    return base:sub(dot)
end

--- The extension of the basename, from its last dot, or `""`. A leading
--- dot is not an extension.
---
--- ```lua
--- path.ext("archive.tar.gz")  --> ".gz"
--- path.ext(".bashrc")         --> ""
--- ```
---@param p string
---@return string
function path.ext(p)
    check(1, "ext", p)
    return ext_of(path.basename(p))
end

--- The basename without its extension.
---
--- ```lua
--- path.stem("archive.tar.gz")  --> "archive.tar"
--- ```
---@param p string
---@return string
function path.stem(p)
    check(1, "stem", p)
    local base = path.basename(p)
    return base:sub(1, #base - #ext_of(base))
end

--- `p`, normalized, with its extension replaced by `ext` (with or without
--- the dot; `""` removes it).
---
--- ```lua
--- path.with_ext("a/b.tar.gz", ".zip")  --> "a/b.tar.zip"
--- path.with_ext("main.lua", "")        --> "main"
--- ```
---@param p string
---@param ext string
---@return string
function path.with_ext(p, ext)
    check(1, "with_ext", p)
    check(2, "with_ext", ext)
    if ext ~= "" and ext:sub(1, 1) ~= "." then
        ext = "." .. ext
    end
    local clean = path.normalize(p)
    return clean:sub(1, #clean - #ext_of(path.basename(clean))) .. ext
end

--- Whether `p` starts with `/`.
---
--- ```lua
--- path.is_absolute("/etc")  --> true
--- ```
---@param p string
---@return boolean
function path.is_absolute(p)
    check(1, "is_absolute", p)
    return p:sub(1, 1) == "/"
end

--- The path that leads from `base` to `target`, lexically. Both must be
--- absolute or both relative; otherwise, or when `base` has a `..` that
--- cannot be followed, `nil, message, "invalid"`.
---
--- ```lua
--- path.relative("/srv/app", "/srv/lib/x")  --> "../lib/x"
--- ```
---@param base string
---@param target string
---@return string? relative
---@return string? err
---@return string? code
function path.relative(base, target)
    check(1, "relative", base)
    check(2, "relative", target)
    local from, from_absolute = components(base)
    local to, to_absolute = components(target)
    local function invalid(reason)
        return nil, ("path.relative: %s from %s: %s"):format(target, base, reason), "invalid"
    end
    if from_absolute ~= to_absolute then
        return invalid("one path is absolute and the other is not")
    end
    local common = 0
    while common < #from and common < #to and from[common + 1] == to[common + 1] do
        common = common + 1
    end
    local out = {}
    for i = common + 1, #from do
        if from[i] == ".." then
            return invalid("the base goes above a directory it cannot name")
        end
        out[#out + 1] = ".."
    end
    for i = common + 1, #to do
        out[#out + 1] = to[i]
    end
    return assemble(out, false)
end

--- Whether `prefix` is `p` or one of its ancestors, by whole components
--- (both normalized).
---
--- ```lua
--- path.starts_with("/srv/app", "/srv")  --> true
--- path.starts_with("/srv2", "/srv")     --> false
--- ```
---@param p string
---@param prefix string
---@return boolean
function path.starts_with(p, prefix)
    check(1, "starts_with", p)
    check(2, "starts_with", prefix)
    local parts, absolute = components(p)
    local head, head_absolute = components(prefix)
    if absolute ~= head_absolute or #head > #parts then
        return false
    end
    if #head == 0 and not absolute and parts[1] == ".." then
        return false -- "." is not an ancestor of "../x"
    end
    for i = 1, #head do
        if parts[i] ~= head[i] then
            return false
        end
    end
    return true
end

return path
