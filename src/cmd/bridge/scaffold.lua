-- `luna bridge init [dir]` (internals/specs/luna-bridge.md): the SDK, `[bridge]` and the modules directory.
local fs = require("@std.fs")
local toml = require("@std.toml")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local scaffold = {}

-- Writes `text` to `path` unless something is there; says which.
local function put(path, shown, text)
  if fs.lstat(path) then
    io.stdout:write(t("kept {path} as is", { path = shown }), "\n")
    return
  end
  local ok, err = fs.write(path, text, { parents = true })
  if not ok then ui.fail("bridge", err, "E1403") end
  io.stdout:write(t("wrote {path}", { path = shown }), "\n")
end

local function source(name)
  return assert(internal.embedded("luna.cmd.bridge." .. name))
end

---The SDK's text with the project's directory written in.
---@param root string
---@return string
function scaffold.sdk(root)
  local text = source("sdk.init")
  local line = "local ROOT = nil -- `luna bridge init` writes the project's directory here"
  local at = text:find(line, 1, true)
  assert(at, "the SDK has no ROOT line")
  local quoted = ("%q"):format(root):gsub("\\\n", "\\n")
  return text:sub(1, at - 1) .. "local ROOT = " .. quoted .. text:sub(at + #line)
end

local function package_name(root)
  local name = (root:match("([^/]+)/*$") or "engine"):lower():gsub("[^a-z0-9_-]", "-"):gsub("^[^a-z]+", "")
  if name == "" then name = "engine" end
  return name:sub(1, 64)
end

function scaffold.run(ctx)
  local dir = ctx.args.dir or "."
  local made, err = fs.mkdir(dir, { parents = true })
  if not made and not fs.is_dir(dir) then ui.fail("bridge", err, "E1403") end
  local root = assert(fs.realpath(dir))
  local function shown(path) return dir == "." and path or (dir:gsub("/+$", "") .. "/" .. path) end
  local toml_path = root .. "/Luna.toml"
  local text = fs.read(toml_path)
  local parsed
  if text then
    local loaded, load_err, load_code = config.load(root)
    if not loaded then ui.fail("bridge", load_err, load_code) end
    parsed = toml.decode(text)
  end
  put(root .. "/luna/init.lua", shown("luna/init.lua"), scaffold.sdk(root))
  local table_text = "[bridge]\nmodules = \"bridge\"\n"
  if not text then
    put(toml_path, shown("Luna.toml"),
      ('[package]\nname = "%s"\nversion = "0.1.0"\n\n'):format(package_name(root)) .. table_text)
  elseif type(parsed) ~= "table" or parsed.bridge == nil then
    local ok, write_err = fs.write(toml_path, text .. (text:sub(-1) == "\n" and "\n" or "\n\n") .. table_text)
    if not ok then ui.fail("bridge", write_err, "E1403") end
    io.stdout:write(t("added [bridge] to {path}", { path = shown("Luna.toml") }), "\n")
  else
    io.stdout:write(t("kept {path} as is", { path = shown("Luna.toml") }), "\n")
  end
  fs.mkdir(root .. "/bridge", { parents = true })
  return 0
end

return scaffold
