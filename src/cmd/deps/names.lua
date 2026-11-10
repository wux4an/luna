-- Names of dependencies (internals/specs/dependencies.md): a git repository by its
-- path, Go style (`github.com/rxi/json.lua`).
local t = require("luna.cmd.lib.i18n")

local names = {}

-- A host: lowercase labels with a dot, maybe `:port`.
local function valid_host(host)
  local name, port = host:match("^([^:]+):?(%d*)$")
  if not name or #name > 253 then return false end
  if host:find(":", 1, true) and port == "" then return false end
  if not name:find(".", 1, true) then return false end
  for label in (name .. "."):gmatch("([^.]*)%.") do
    if not label:match("^[a-z0-9][a-z0-9-]*$") then return false end
  end
  return true
end

---Parses a dependency name.
---@param text string
---@return {name: string, host: string, path: string}? parsed `name` is canonical
---@return string? message
---@return string? code E1201
function names.parse(text)
  if type(text) ~= "string" or text == "" then
    return nil, t("a dependency name cannot be empty"), "E1201"
  end
  if text:find("^%a[%w+.-]*://") then
    return nil, t("{name}: write the name without a scheme (github.com/owner/repo)", { name = text }), "E1201"
  end
  local host, path = text:match("^([^/]+)/(.+)$")
  if not host or not valid_host(host) then
    return nil, t("{name} is not <host>/<path>, the name of a git repository", { name = text }), "E1201"
  end
  local count = 0
  for component in (path .. "/"):gmatch("([^/]*)/") do
    count = count + 1
    if component == "" or component == "." or component == ".." or not component:match("^[%w._~-]+$") then
      return nil, t("{name}: the path must be components of letters, digits, . _ ~ -", { name = text }), "E1201"
    end
  end
  if count < 2 then
    return nil, t("{name}: a git name is <host>/<owner>/<repository>", { name = text }), "E1201"
  end
  if path:sub(-4) == ".git" then
    return nil, t("{name}: leave out the .git suffix", { name = text }), "E1201"
  end
  return { name = host .. "/" .. path, host = host, path = path }
end

---Splits a command-line argument `name[@version|@commit|@latest]`.
---@param arg string
---@return string name
---@return string? at the text after the last `@`
function names.split(arg)
  local name, at = arg:match("^(.*)@([^@]*)$")
  if name then return name, at end
  return arg, nil
end

---Does `text` look like a git commit (7 to 40 hex digits, no dots)?
---@param text string
---@return boolean
function names.is_commit(text)
  return #text >= 7 and #text <= 40 and text:match("^%x+$") ~= nil
end

---The directory of a package under `.luna/deps/` (and in messages about trees): one path component,
---the canonical name with every character that is not a letter, digit, `.`, `_`, `~` or `-` written as `%XX`
---(`github.com%2Fa%2Fb`). One component means no package's directory is inside another's
---(`github.com/a/b` and `github.com/a/b/c` would nest), and `%` is itself escaped, so two names never share a directory.
---@param name string canonical
---@return string
function names.dir(name)
  local dir = name:gsub("[^%w._~%-]", function(char) return ("%%%02X"):format(char:byte()) end)
  -- a directory that is a whole `.` or `..` would be a path component of its own meaning
  if dir == "." or dir == ".." then dir = dir:gsub("%.", "%%2E") end
  return dir
end

return names
