-- The permissions of a build script (internals/specs/build-script.md,
-- Deno's model): `net`, `run:<name>`, `env:<NAME>` and `read:<absolute path>`.
local t = require("luna.cmd.lib.i18n")

local permissions = {}

---The kinds of permission, in the order the flags list them.
permissions.KINDS = { "net", "run", "env", "read" }

---A permission written as `kind` or `kind:value`.
---@param text string
---@return {kind: string, value: string?}? permission
---@return string? problem why it is not one
function permissions.parse(text)
  local kind, value = text:match("^(%a+):(.*)$")
  kind = kind or text
  if kind == "net" then
    if value then return nil, t("net takes no value") end
    return { kind = "net" }
  elseif kind == "run" then
    if not value or value == "" or value:find("[/%z]") then return nil, t("run needs a program name, as run:docker") end
    return { kind = "run", value = value }
  elseif kind == "env" then
    if not value or not value:match("^[%w_]+$") then return nil, t("env needs a variable name, as env:HOME") end
    return { kind = "env", value = value }
  elseif kind == "read" then
    if not value or value:sub(1, 1) ~= "/" or value:find("%z") then
      return nil, t("read needs an absolute path, as read:/opt/sdk")
    end
    return { kind = "read", value = value }
  end
  return nil, t("not a permission: use net, run:<name>, env:<NAME> or read:<path>")
end

return permissions
