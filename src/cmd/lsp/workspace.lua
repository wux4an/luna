-- luna lsp's workspace (internals/specs/luna-lsp.md): the editor's folder, the
-- project it is in (the nearest Luna.toml, as every command finds it), the
-- lints' levels and the settings LuaLS gets, which are luna lint's.
local fs = require("@std.fs")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")

local workspace = {}

---A file uri's path.
---@param uri string
---@return string?
function workspace.path(uri)
  local rest = type(uri) == "string" and uri:match("^file://(.*)$")
  if not rest then return nil end
  local path = rest:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  -- (Windows: `file:///c%3A/a/b` is the path `C:/a/b`)
  local drive, tail = path:match("^/(%a):(/.*)$")
  if drive then path = drive:upper() .. ":" .. tail end
  return path
end

---A file uri's path through any links (the project's root is a real
---path: a folder opened through a link has the same files), or nil.
---@param uri string
---@return string?
function workspace.real(uri)
  local path = workspace.path(uri)
  if not path then return nil end
  local dir, name = path:match("^(.*)/([^/]*)$")
  -- The file may be new (not saved yet): its directory's real path.
  local real_dir = dir and fs.realpath(dir ~= "" and dir or "/")
  return fs.realpath(path) or (real_dir and real_dir .. "/" .. name) or path
end

---A path's file uri (LSP's: reserved characters escaped).
---@param path string
---@return string
function workspace.uri(path)
  -- (Windows: `C:/a/b` is `file:///c%3A/a/b`, as editors write it)
  local drive, tail = path:match("^(%a):(/.*)$")
  if drive then path = "/" .. drive:lower() .. ":" .. tail end
  return "file://" .. path:gsub("[^%w/%-%._~]", function(c) return ("%%%02X"):format(c:byte()) end)
end

---The folder of an `initialize` request: its first workspace folder, else
---its root uri or path, else the current directory.
---@param params table
---@return string
function workspace.folder(params)
  params = type(params) == "table" and params or {}
  local folders = type(params.workspaceFolders) == "table" and params.workspaceFolders or {}
  local first = type(folders[1]) == "table" and folders[1] or {}
  local path = workspace.path(first.uri) or workspace.path(params.rootUri)
    or (type(params.rootPath) == "string" and params.rootPath) or "."
  return fs.realpath(path) or fs.absolute(path) or path
end

-- Whether `path` is `dir` or under it.
local function within(path, dir)
  return path == dir or path:sub(1, #dir + 1) == dir .. "/"
end

---The workspace of `folder`: `{folder, root, project, levels, options}`,
---`options` being LuaLS's (luals.settings'). A Luna.toml that does not
---load gives the workspace without a project and the error (message and
---code) as second and third results.
---@param folder string
---@return table workspace
---@return string? message
---@return string? code
function workspace.load(folder)
  local project, err, code
  local root = config.find(folder)
  if root then project, err, code = config.load(root) end
  local levels = require("luna.cmd.lint.levels").resolve(project and project.lint.levels)
  local options = require("luna.cmd.lint.engine").luals_options(
    { levels = levels, project = project, language = t.language }, folder)
  -- luna's own repository: @std is its sources (as luna lint does for them).
  local std = fs.realpath(require("luna.internal").prefix() .. "/src/std")
  if std and (within(folder, std) or within(std, folder)) then options.std_source = std end
  options.templates = true
  return { folder = folder, root = root, project = project, levels = levels, options = options }, err, code
end

return workspace
