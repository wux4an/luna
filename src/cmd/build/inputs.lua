-- What a build script read, as digests (internals/specs/build-script.md): the
-- child records an input as it reads it, and the driver compares the same
-- digests before the next run, so they cannot disagree. A digest is a
-- hash of what the input is now, or "-" when it is missing.
local fs = require("@std.fs")
local permissions = require("luna.cmd.build.permissions")
local internal = require("luna.internal")

local inputs = {}

-- The prefix of the command's variables in the child's own environment
-- (luna.cmd.build.script gives them, luna.cmd.build.child takes them).
inputs.ENV_PREFIX = "LUNA_BUILD_ENV_"

inputs.KINDS = { "file", "kind", "list", "glob", "env", "perm" }

local function hash(text)
  return internal.sha256(text)
end

---The digest of an input.
---  - `file`: a file's content (`-`: not a readable file);
---  - `kind`: what a path is, `file`, `dir` or `-` (it does not exist);
---  - `list`: the names in a directory (`-`: it cannot be listed);
---  - `glob`: the paths a pattern matches, relative to `root`;
---  - `env`: an environment variable's value (`-`: unset);
---  - `perm`: whether an access (`kind` or `kind:value`) is granted by
---    `[build] allow` and the flags, `allowed` or `denied`. The child records
---    what it decided, a prompt's answer included, so a refusal that is
---    granted later, and an access a prompt allowed that is no longer granted,
---    both rerun the script.
---@param kind string
---@param key string a path (absolute), a pattern or a variable name
---@param root string the project's root
---@param env? table<string, string> the variables, for `env`
---@param grants? table the grants of the command, for `perm`
---@return string
function inputs.digest(kind, key, root, env, grants)
  if kind == "file" then
    local content = fs.is_file(key) and fs.read(key)
    return content and hash(content) or "-"
  elseif kind == "kind" then
    return fs.is_file(key) and "file" or fs.is_dir(key) and "dir" or "-"
  elseif kind == "list" then
    local names = fs.list(key)
    return names and hash(table.concat(names, "\n")) or "-"
  elseif kind == "glob" then
    local prefix = permissions.to_slash(root) .. "/"
    local paths = fs.glob(permissions.is_absolute(key) and key or prefix .. key, { ignore_errors = true })
    if not paths then return "-" end
    for i, path in ipairs(paths) do
      path = permissions.to_slash(path)
      paths[i] = path:sub(1, #prefix) == prefix and path:sub(#prefix + 1) or path
    end
    return hash(table.concat(paths, "\n"))
  elseif kind == "env" then
    local value = env and env[key]
    return value ~= nil and hash("v" .. value) or "-"
  elseif kind == "perm" then
    local access, value = key:match("^(%a+):(.*)$")
    local granted = require("luna.cmd.build.permissions").granted(grants or {}, access or key, value)
    return granted and "allowed" or "denied"
  end
  error("unknown kind of input: " .. tostring(kind), 2)
end

return inputs
