-- luna fmt on an open document's text (internals/specs/luna-lsp.md), for the
-- editor's formatting and for codestyle-check: the project's style
-- ([fmt] over luna's), the fixed point, the same-program check and the
-- sorted requires, as `luna fmt` writes files.
local fs = require("@std.fs")
local format = require("luna.cmd.fmt.format")
local excluded = require("luna.cmd.lib.exclude")
local from_cwd = require("luna.cmd.lib.paths").from_cwd
local workspace = require("luna.cmd.lsp.workspace")

local lsp_format = {}

---Whether luna fmt formats the file of `uri` in `ws`: a Lua file not under
---[fmt].exclude.
---@param ws table
---@param uri string
---@return boolean
function lsp_format.applies(ws, uri)
  local file = workspace.real(uri)
  if not file or not file:match("%.lua$") then return false end
  local root, fmt = ws.root, ws.project and ws.project.fmt
  if root and fmt and fmt.exclude and file:sub(1, #root + 1) == root .. "/" then
    return not excluded(file:sub(#root + 2), fmt.exclude)
  end
  return true
end

---`text` (the document of `uri`) in the project's style: the text, or nil
---and a problem `{code, message}` (luna fmt's: E0901 does not parse, E0902
---not the same program, E0903 does not settle; E0001/E0002 when it cannot
---run).
---@param ws table
---@param uri string
---@param text string
---@return string? formatted
---@return {code: string, message: string}? problem
function lsp_format.text(ws, uri, text)
  local dir, dir_err = fs.temp_dir()
  if not dir then return nil, { code = "E0001", message = tostring(dir_err) } end
  local file = dir .. "/document.lua"
  local ok, write_err = fs.write(file, text)
  if not ok then
    fs.remove(dir, { recursive = true })
    return nil, { code = "E0001", message = tostring(write_err) }
  end
  local options, luna = require("luna.cmd.fmt.style").resolve(ws.project and ws.project.fmt)
  local results, err = format.files({ file }, options)
  fs.remove(dir, { recursive = true })
  if not results then return nil, { code = "E0002", message = tostring(err) } end
  local result = results[file]
  local path = workspace.path(uri) or uri
  local problem = format.problem(result.status, from_cwd(path))
  if problem then return nil, problem end
  if result.status == "unreadable" then return nil, { code = "E0001", message = tostring(result.message) } end
  return format.final(result, luna)
end

return lsp_format
