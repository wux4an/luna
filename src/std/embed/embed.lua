---@meta
-- @std.embed: files declared in code and baked into binaries by `luna build`
-- (src/std/embed/native.c, internals/specs/std-embed.md). Under `luna run` the
-- same calls read the files from disk.
--
-- Declarations must use literal strings in the call itself, so that
-- `luna build` can find them; patterns are relative to the directory of the
-- file that declares them. Each path component is a shell pattern (`*`,
-- `?`, `[...]`); a leading `.` must be matched explicitly. A directory
-- embeds its whole tree, without hidden entries.

---@class std.embed
local embed = {}

---@class std.embed.entry
---@field name string
---@field path string
---@field is_dir boolean
---@field size? integer only for files

--- A read-only file system with the files embedded by `embed.files`.
---@class std.embed.fs
local fs = {}

--- Declares the files matched by the patterns and returns them as a file
--- system. A pattern without matches is an error (at build time in
--- `luna build`, when called under `luna run`).
---
--- ```lua no-run
--- local site = embed.files("static", "templates/*.html")
--- local page = assert(site:read("templates/index.html"))
--- ```
---@param pattern string
---@param ... string more patterns
---@return std.embed.fs
function embed.files(pattern, ...) end

--- Declares one file and returns its contents.
---
--- ```lua no-run
--- local schema = embed.file("schema.sql")
--- ```
---@param path string a pattern that matches exactly one file
---@return string
function embed.file(path) end

--- Contents of an embedded file.
---
--- ```lua no-run
--- # local site ---@type any
--- local html, err = site:read("templates/index.html")
--- ```
---@param path string
---@return string? contents
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function fs:read(path) end

--- Whether `path` is an embedded file or a directory that contains one.
---
--- ```lua ignore
--- if site:exists("static/img") then ... end
--- ```
---@param path string
---@return boolean
function fs:exists(path) end

--- Size of an embedded file in bytes.
---
--- ```lua no-run
--- # local site ---@type any
--- print(site:size("static/logo.png"))
--- ```
---@param path string
---@return integer? size
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function fs:size(path) end

--- Entries of a directory (`""` or nil for the root), sorted by name.
---
--- ```lua no-run
--- # local site ---@type any
--- for _, entry in ipairs(assert(site:list("static"))) do
---     print(entry.name, entry.is_dir, entry.size)
--- end
--- ```
---@param dir? string
---@return std.embed.entry[]? entries
---@return string? err
---@return string? code a stable error code (internals/specs/std-conventions.md)
function fs:list(dir) end

--- Every embedded file path, sorted.
---
--- ```lua no-run
--- # local site ---@type any
--- for _, path in ipairs(site:paths()) do print(path) end
--- ```
---@return string[]
function fs:paths() end

return embed
