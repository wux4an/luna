-- Joins, splits and cleans paths as strings, without touching the disk.
--
-- A path is a string, and `/` is its only separator. No function reads a
-- file or the working directory. To ask the disk, for example for the
-- absolute path of a file, use [`@std.fs`].
--
-- Wrong argument types raise. [`relative`] is the only function that can
-- fail: it returns `nil, message, code`.
--
-- # Examples
--
-- ```lua
-- local path = require("@std.path")
-- local config = path.join("app", "config", "../settings.toml")
-- config --> "app/settings.toml"
-- path.dirname(config) --> "app"
-- path.with_ext(config, ".json") --> "app/settings.json"
-- ```
--
-- # Topics
--
-- ## Building paths
-- - [`join`]
-- - [`normalize`]
--
-- ## Taking paths apart
-- - [`split`]
-- - [`dirname`]
-- - [`basename`]
-- - [`parts`]
--
-- ## Extensions
-- - [`ext`]
-- - [`stem`]
-- - [`with_ext`]
--
-- ## Comparing paths
-- - [`is_absolute`]
-- - [`relative`]
-- - [`starts_with`]
--
-- ## The separator
-- - [`separator`]

-- (Developer note: the spec is internals/specs/std-path.md.)

---@class std.path
local path = {}

--- The separator between the components of a path: `"/"`.
path.separator = "/"

local function check(n, func, value)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

-- The components of a normalized path and whether it is absolute:
-- "/a/../b" -> {"b"}, true; "../x" -> {"..", "x"}, false; "." -> {}, false.
-- Windows (Lua's directory separator is `\` there): `\` is a separator too and `C:/` is an absolute root. Text-only, as the
-- rest of the module: the drive is kept as written.
local WINDOWS = package.config:sub(1, 1) == "\\"

local function components(p)
  local drive
  if WINDOWS then
    p = p:gsub("\\", "/")
    drive = p:match("^(%a:)/")
    if drive then p = p:sub(3) end
  end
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
  return out, absolute, drive
end

local function assemble(parts, absolute, drive)
  local joined = table.concat(parts, "/")
  if absolute then
    return (drive or "") .. "/" .. joined
  end
  return joined == "" and "." or joined
end

--- Cleans a path by its text, without touching the disk.
---
--- Drops `.` components and repeated `/`, resolves `x/..` pairs and removes
--- the trailing `/`. An empty result is `"."`. A `..` right after the root
--- is dropped; a relative `..` that cannot be resolved stays.
---
--- # Examples
---
--- ```lua
--- path.normalize("./a//b/../c/") --> "a/c"
--- ```
---
--- With a `..` right after the root:
---
--- ```lua
--- path.normalize("/../x") --> "/x"
--- ```
---@param p string the path to clean
---@return string normalized the cleaned path
function path.normalize(p)
  check(1, "normalize", p)
  return assemble(components(p))
end

--- Joins the parts with `/` and normalizes the result.
---
--- Empty parts are ignored, and `join()` is `"."`. An absolute part does
--- not reset the result: `join("a", "/b")` is `"a/b"`.
---
--- # Examples
---
--- ```lua
--- path.join("src", "lib", "../util.lua") --> "src/util.lua"
--- ```
---
--- With no parts:
---
--- ```lua
--- path.join() --> "."
--- ```
---@param ... string the parts to join, in order
---@return string joined the normalized result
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

--- Splits a path after its last `/`.
---
--- Joining `dir` and `base` gives `p` back. Without a `/`, `dir` is `""`.
---
--- # Examples
---
--- ```lua
--- path.split("a/b") --> "a/", "b"
--- ```
---
--- Without a `/`, the directory is empty:
---
--- ```lua
--- path.split("b") --> "", "b"
--- ```
---@param p string the path to split
---@return string dir everything up to and including the last `/`
---@return string base what follows the last `/`
function path.split(p)
  check(1, "split", p)
  local dir = p:match("^(.*/)") or ""
  return dir, p:sub(#dir + 1)
end

--- Lists the normalized components of a path, first to last.
---
--- An absolute path starts with `"/"`. A path with no components, such as
--- `"."`, gives an empty array.
---
--- # Examples
---
--- ```lua
--- path.parts("/a/b") --> {"/", "a", "b"}
--- ```
---
--- With no components:
---
--- ```lua
--- path.parts(".") --> {}
--- ```
---@param p string the path to take apart
---@return string[] parts the components; `"/"` first when absolute
function path.parts(p)
  check(1, "parts", p)
  local parts, absolute, drive = components(p)
  if absolute then
    table.insert(parts, 1, (drive or "") .. "/")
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

--- Returns the directory of a path, normalized.
---
--- `"."` for a bare name, and `"/"` for the root. Trailing slashes are
--- ignored.
---
--- # Examples
---
--- ```lua
--- path.dirname("/srv/app/main.lua") --> "/srv/app"
--- ```
---
--- Trailing slashes are ignored:
---
--- ```lua
--- path.dirname("a/b/") --> "a"
--- ```
---@param p string the path
---@return string dir the normalized directory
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

--- Returns the last component of a path.
---
--- `"/"` for the root, and `"."` for `""`. Trailing slashes are ignored.
---
--- # Examples
---
--- ```lua
--- path.basename("/srv/app/main.lua") --> "main.lua"
--- ```
---
--- Trailing slashes are ignored:
---
--- ```lua
--- path.basename("x/") --> "x"
--- ```
---@param p string the path
---@return string base the last component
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

--- Returns the extension of a path, or `""`.
---
--- The extension is what follows the last dot of the basename. A leading
--- dot is not an extension: `".bashrc"` has none. A dot at the end, as in
--- `"a."`, gives `"."`.
---
--- # Examples
---
--- ```lua
--- path.ext("archive.tar.gz") --> ".gz"
--- ```
---
--- A leading dot is not an extension:
---
--- ```lua
--- path.ext(".bashrc") --> ""
--- ```
---@param p string the path
---@return string ext the extension with its dot, or `""`
function path.ext(p)
  check(1, "ext", p)
  return ext_of(path.basename(p))
end

--- Returns the basename of a path without its extension.
---
--- # Examples
---
--- ```lua
--- path.stem("archive.tar.gz") --> "archive.tar"
--- ```
---@param p string the path
---@return string stem the basename without its extension
function path.stem(p)
  check(1, "stem", p)
  local base = path.basename(p)
  return base:sub(1, #base - #ext_of(base))
end

--- Returns `p`, normalized, with its extension replaced by `ext`.
---
--- A path with no extension gets one. `""` removes the extension.
---
--- # Examples
---
--- ```lua
--- path.with_ext("a/b.tar.gz", ".zip") --> "a/b.tar.zip"
--- ```
---
--- The dot is optional, and `""` removes the extension:
---
--- ```lua
--- path.with_ext("a/b", "lua") --> "a/b.lua"
--- path.with_ext("main.lua", "") --> "main"
--- ```
---@param p string the path
---@param ext string the extension to set, with or without its dot
---@return string path the normalized path with the extension replaced
function path.with_ext(p, ext)
  check(1, "with_ext", p)
  check(2, "with_ext", ext)
  if ext ~= "" and ext:sub(1, 1) ~= "." then
    ext = "." .. ext
  end
  local clean = path.normalize(p)
  return clean:sub(1, #clean - #ext_of(path.basename(clean))) .. ext
end

--- Returns `true` if a path starts with `/`.
---
--- # Examples
---
--- ```lua
--- path.is_absolute("/etc") --> true
--- ```
---
--- A path without a leading `/` is relative:
---
--- ```lua
--- path.is_absolute("./a") --> false
--- ```
---@param p string the path
---@return boolean absolute whether the path starts with `/`
function path.is_absolute(p)
  check(1, "is_absolute", p)
  if WINDOWS and (p:find("^%a:[/\\]") or p:sub(1, 1) == "\\") then return true end
  return p:sub(1, 1) == "/"
end

--- Returns the path that leads from `base` to `target`, both normalized.
---
--- Both paths must be absolute, or both relative. Fails when `base` has a
--- `..` that `target` does not share: the directory it names is unknown.
---
--- # Examples
---
--- ```lua
--- path.relative("/srv/app", "/srv/lib/x") --> "../lib/x"
--- ```
---
--- Paths that cannot be related fail:
---
--- ```lua
--- local relative, message, code = path.relative("..", "a")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: one path is absolute and the other is not, or `base` has a `..` that `target` does not share.
---@param base string the directory the path starts from
---@param target string the path to reach
---@return string? relative the path from `base` to `target`
---@return string? message why the two paths cannot be related
---@return string? code a stable code (see Errors)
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

--- Returns `true` if `prefix` is `p` or one of its ancestors.
---
--- The comparison is by whole components: `"/srv2"` does not start with
--- `"/srv"`.
---
--- # Examples
---
--- ```lua
--- path.starts_with("/srv/app", "/srv") --> true
--- ```
---
--- Only whole components match:
---
--- ```lua
--- path.starts_with("/srv2", "/srv") --> false
--- ```
---@param p string the path to test
---@param prefix string the path that may be `p` or an ancestor of it
---@return boolean starts whether `p` starts with `prefix`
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
