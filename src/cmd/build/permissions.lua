-- The permissions of a build script (internals/specs/build-script.md,
-- Deno's model): `net`, `run:<name>`, `env:<NAME>` and `read:<absolute path>`.
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local permissions = {}

-- Paths and names on this host (internals/specs/build-script.md): Windows
-- has drives (`C:/x`) and shares (`//server/share`) that start an absolute
-- path, `\` separates components as `/` does, and names are
-- case-insensitive. Each helper takes `windows` (default: this host) so both
-- kinds of host can be tested from either.

---Whether luna runs on Windows.
---@return boolean
function permissions.is_windows()
  return internal.host_triple():find("windows", 1, true) ~= nil
end

local function windows_of(windows)
  if windows == nil then return permissions.is_windows() end
  return windows
end

---The path with `/` separators (on Windows `\` is one too).
---@param path string
---@param windows? boolean
---@return string
function permissions.to_slash(path, windows)
  if windows_of(windows) then return (path:gsub("\\", "/")) end
  return path
end

---Whether a path is absolute: `/…`, and on Windows `C:/…` or `\…`.
---@param path string
---@param windows? boolean
---@return boolean
function permissions.is_absolute(path, windows)
  path = permissions.to_slash(path, windows)
  if path:sub(1, 1) == "/" then return true end
  return windows_of(windows) and path:match("^%a:/") ~= nil
end

---Splits a path into its root (`""`, a drive such as `C:`, or a share such as `//server/share`) and the
---rest, which starts with `/` when the path is absolute.
---@param path string
---@param windows? boolean
---@return string root
---@return string rest
function permissions.split(path, windows)
  path = permissions.to_slash(path, windows)
  if not windows_of(windows) then return "", path end
  local drive = path:match("^(%a:)")
  if drive then return drive, path:sub(3) end
  local server, share = path:match("^//([^/]+)/([^/]+)")
  if server then
    local root = "//" .. server .. "/" .. share
    return root, path:sub(#root + 1)
  end
  return "", path
end

---An absolute path with its `.` and `..` resolved (lexically: a link is not followed).
---@param path string an absolute path
---@param windows? boolean
---@return string
function permissions.normalize(path, windows)
  local root, rest = permissions.split(path, windows)
  local parts = {}
  for part in rest:gmatch("[^/]+") do
    if part == ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return root .. "/" .. table.concat(parts, "/")
end

---A path as a permission compares it: lower case on Windows, unchanged elsewhere.
---@param path string
---@param windows? boolean
---@return string
function permissions.folded(path, windows)
  if windows_of(windows) then return path:lower() end
  return path
end

---Whether two paths (or names) are the same.
---@param a string
---@param b string
---@param windows? boolean
---@return boolean
function permissions.same(a, b, windows)
  return permissions.folded(a, windows) == permissions.folded(b, windows)
end

---Whether a path is inside a directory (or is it).
---@param path string
---@param dir string
---@param windows? boolean
---@return boolean
function permissions.inside(path, dir, windows)
  path = permissions.folded(permissions.to_slash(path, windows), windows)
  dir = permissions.folded(permissions.to_slash(dir, windows), windows)
  local prefix = dir:sub(-1) == "/" and dir or dir .. "/"
  return path == dir or path:sub(1, #prefix) == prefix
end

---The last component of a path.
---@param path string
---@param windows? boolean
---@return string
function permissions.base(path, windows)
  return permissions.to_slash(path, windows):match("[^/]*$")
end

---A program's name without the `.exe` of Windows (`tool.exe` and `tool` are one program there).
---@param name string
---@param windows? boolean
---@return string
function permissions.program_name(name, windows)
  if not windows_of(windows) then return name end
  return (name:gsub("%.[eE][xX][eE]$", ""))
end

---Whether a program is a bare name (looked up on `PATH`), not a path.
---@param name string
---@param windows? boolean
---@return boolean
function permissions.bare(name, windows)
  if name:find("/", 1, true) then return false end
  if windows_of(windows) then return not name:find("[\\:]") end
  return true
end

---The names of the variables Windows programs need to run (and that a child keeps); none elsewhere.
---@param windows? boolean
---@return string[]
function permissions.system_names(windows)
  if not windows_of(windows) then return {} end
  return { "SYSTEMROOT", "TEMP", "TMP" }
end

-- Valid UTF-8 that a terminal obeys as it would a control: C1 controls
-- (U+0080-U+009F), the marks that reorder text (U+061C, U+200E, U+200F,
-- U+202A-U+202E, U+2066-U+2069).
local function risky(sequence)
  local a, b, c = sequence:byte(1, 3)
  if a == 0xC2 then return b <= 0x9F end
  if a == 0xD8 then return b == 0x9C end
  if a == 0xE2 and b == 0x80 then return c == 0x8E or c == 0x8F or (c >= 0xAA and c <= 0xAE) end
  return a == 0xE2 and b == 0x81 and c >= 0xA6 and c <= 0xA9
end

local function hex(bytes)
  return (bytes:gsub(".", function(char) return ("\\x%02x"):format(char:byte()) end))
end

-- `text` as a terminal may show it: C0 controls (but for the ones `keep` names), DEL, C1 controls, the
-- marks that reorder text and the bytes that are not UTF-8 written as `\xNN`.
local function scrub(text, keep)
  text = text:gsub("[%c\127]", function(char)
    if keep and keep:find(char, 1, true) then return char end
    return ("\\x%02x"):format(char:byte())
  end)
  local out, i, n = {}, 1, #text
  while i <= n do
    local byte = text:byte(i)
    local length = byte < 0x80 and 1 or (byte >= 0xC2 and byte <= 0xDF) and 2 or (byte >= 0xE0 and byte <= 0xEF) and 3
      or (byte >= 0xF0 and byte <= 0xF4) and 4 or 0
    local sequence = length > 0 and text:sub(i, i + length - 1)
    if sequence and #sequence == length and (length == 1 or sequence:sub(2):find("^[\128-\191]+$")) then
      out[#out + 1] = (length > 1 and risky(sequence)) and hex(sequence) or sequence
      i = i + length
    else
      out[#out + 1] = hex(text:sub(i, i))
      i = i + 1
    end
  end
  return table.concat(out)
end

---Text that came from a dependency (a label, a command, a name) as one line of a message: control
---characters, DEL, C1 controls, the marks that reorder text and bytes that are not UTF-8 are written as
---`\xNN`, so a terminal never obeys them. Quotes are kept.
---@param value any
---@return string
function permissions.line(value)
  if type(value) == "number" then value = tostring(value) end
  if type(value) ~= "string" then return "(" .. type(value) .. ")" end
  return scrub(value)
end

---As `line`, for text of several lines (what a build printed): newlines and tabs stay.
---@param value any
---@return string
function permissions.text(value)
  if type(value) == "number" then value = tostring(value) end
  if type(value) ~= "string" then return "(" .. type(value) .. ")" end
  return scrub(value, "\n\t")
end

---A value of a request as a message shows it: control characters (an
---escape sequence could draw over the prompt), quotes and backslashes
---written as `\xNN`, `\"` and `\\`; so are the C1 controls, the marks that
---reorder text, and the bytes that are not UTF-8, as a terminal might obey
---them. A value that is not text is its type (its `__tostring` is the
---script's, and does not run here).
---@param value any
---@return string
function permissions.show(value)
  if type(value) == "number" then value = tostring(value) end
  if type(value) ~= "string" then return "(" .. type(value) .. ")" end
  local text = value:gsub('["\\]', function(char) return "\\" .. char end)
  return scrub(text)
end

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
    local separators = permissions.is_windows() and "[/\\%z]" or "[/%z]"
    if not value or value == "" or value:find(separators) then
      return nil, t("run needs a program name, as run:docker")
    end
    return { kind = "run", value = value }
  elseif kind == "env" then
    if not value or not value:match("^[%w_]+$") then return nil, t("env needs a variable name, as env:HOME") end
    return { kind = "env", value = value }
  elseif kind == "read" then
    if not value or not permissions.is_absolute(value) or value:find("%z") then
      return nil, t("read needs an absolute path, as read:/opt/sdk")
    end
    return { kind = "read", value = value }
  end
  return nil, t("not a permission: use net, run:<name>, env:<NAME> or read:<path>")
end

-- The kinds whose flag takes names (`--allow-run=docker,git`), and the flag that all of a kind is.
local LISTED = { run = "allow_run", env = "allow_env", read = "allow_read" }

---The flags of luna build, luna run and luna test that give permissions.
---@return table flags cli flags, to be added to a command's
function permissions.flags()
  local cli = require("@std.cli")
  return {
    allow_net = cli.flag("--allow-net", t("let build.lua download (build.fetch)")),
    allow_run = cli.string("--allow-run", t("programs build.lua may run; bare: any"),
      { placeholder = "a,b" }),
    allow_env = cli.string("--allow-env", t("variables build.lua may read; bare: any"),
      { placeholder = "a,b" }),
    allow_read = cli.string("--allow-read", t("paths build.lua may read; bare: any"),
      { placeholder = "a,b" }),
    allow_all = cli.flag("-A, --allow-all", t("give build.lua every permission")),
    no_prompt = cli.flag("--no-prompt", t("never ask for a permission: refuse it")),
  }
end

---`--allow-run`, `--allow-env` and `--allow-read` without a value mean all of
---them, as in Deno: written as `--allow-x=*`, which the flags take. Only
---the words from `first` up to `--` change.
---@param argv string[]
---@param first integer
---@return string[]
function permissions.expand(argv, first)
  local result, dashes = {}, false
  for i, word in ipairs(argv) do
    if word == "--" then dashes = true end
    local kind = word:match("^%-%-allow%-(%a+)$")
    if i >= first and not dashes and kind and LISTED[kind] then word = word .. "=*" end
    result[i] = word
  end
  return result
end

---The flag a word is, for a command that reads its own flags (`luna run`):
---the field of the flags table and its value, or nil.
---@param word string
---@return string? field
---@return any value
function permissions.parse_word(word)
  if word == "--allow-net" then return "allow_net", true end
  if word == "-A" or word == "--allow-all" then return "allow_all", true end
  if word == "--no-prompt" then return "no_prompt", true end
  local kind, value = word:match("^%-%-allow%-(%a+)=(.*)$")
  if not kind then kind = word:match("^%-%-allow%-(%a+)$") end
  if kind and LISTED[kind] then return LISTED[kind], value or "*" end
  return nil
end

-- "a,b" -> into plus {"a", "b"}; a "*" anywhere -> true
local function names(values, into)
  for _, text in ipairs(values) do
    for name in text:gmatch("[^,]+") do
      if name == "*" then return true end
      into[#into + 1] = name
    end
  end
  return into
end

---What `[build] allow` and the flags give together.
---@param allow string[] the entries of `[build] allow`
---@param flags table the flags (see `flags`; lists are lists of strings)
---@return table grants `{all, net, run, env, read, no_prompt?}`; `run`, `env` and `read`: `true` or a list
function permissions.grants(allow, flags)
  local grants = { all = flags.allow_all == true, net = flags.allow_net == true, run = {}, env = {}, read = {} }
  if flags.no_prompt then grants.no_prompt = true end
  for _, text in ipairs(allow) do
    local permission = permissions.parse(text)
    if permission and permission.kind == "net" then
      grants.net = true
    elseif permission then
      table.insert(grants[permission.kind], permission.value)
    end
  end
  for kind, field in pairs(LISTED) do
    local given = flags[field]
    if type(given) == "string" then given = { given } end
    if given and #given > 0 then
      local list = names(given, grants[kind])
      if list == true then
        grants[kind] = true
      elseif kind == "read" then
        for i, path in ipairs(list) do list[i] = permissions.absolute(path) end
      end
    end
  end
  -- A path is checked once its links are resolved, so a grant is too.
  if type(grants.read) == "table" then
    for i, path in ipairs(grants.read) do grants.read[i] = permissions.to_slash(fs.realpath(path) or path) end
  end
  return grants
end

---An absolute path, from the current directory when it is relative, with `.` and `..` resolved.
---@param path string
---@return string
function permissions.absolute(path)
  if permissions.is_absolute(path) then return permissions.normalize(path) end
  local cwd = fs.absolute(".")
  if not cwd then return path end
  return permissions.normalize(cwd .. "/" .. path)
end

---Whether the grants allow an access.
---@param grants table
---@param kind string net, run, env or read
---@param value? string a program, a variable or an absolute path
---@return boolean
function permissions.granted(grants, kind, value)
  if grants.all then return true end
  if kind == "net" then return grants.net == true end
  local list = grants[kind]
  if list == true then return true end
  for _, item in ipairs(list or {}) do
    if value == nil then
      -- (nothing to compare)
    elseif kind == "read" then
      if permissions.inside(value, item) then return true end
    elseif kind == "run" then
      if permissions.same(permissions.program_name(item), permissions.program_name(value)) then return true end
    elseif permissions.same(item, value) then
      return true
    end
  end
  return false
end

---The name of an access as an input of the script: `kind` or `kind:value`.
---@param kind string
---@param value? string
---@return string
function permissions.key(kind, value)
  return value and (kind .. ":" .. value) or kind
end

---The flag and the `[build] allow` entry that grant an access.
---@param kind string
---@param value? string
---@return string flag
---@return string entry
function permissions.hint(kind, value)
  if kind == "net" or not value then return "--allow-" .. kind, kind end
  return ("--allow-%s=%s"):format(kind, value), ("%s:%s"):format(kind, value)
end

---The checker of one run, in the child: what is granted is allowed, the
---rest is asked on a terminal, or refused. Nothing outlives the process.
---@param request {grants: table, script: string}
---@param where fun(): string where the script is, as `build.lua:12`
---@param record? fun(kind: string, key: string, digest: string) records each decision as an input of the script
---@return {check: fun(kind: string, value: string?, api: string, shown: string?): boolean?, string?}
function permissions.new(request, where, record)
  local self = {}
  local everything, decided = {}, {}
  local interactive

  local out = request.stderr or io.stderr
  local input = request.stdin or io.stdin

  local function ask(kind, value, api)
    local flag = permissions.hint(kind)
    local who = permissions.line(request.label or request.script)
    local about = value and
      t('{script} requests {kind} access to "{target}".', { script = who, kind = kind, target = value })
      or t("{script} requests {kind} access.", { script = who, kind = kind })
    out:write("┏ ⚠️  ", about, "\n",
      "┠─ ", t("Requested by `{api}` at {where}.", { api = permissions.line(api), where = permissions.line(where()) }),
      "\n",
      kind == "run" and ("┠─ " .. t("The program runs with your rights, outside the sandbox.") .. "\n") or "",
      "┠─ ", t("Learn more at: luna --explain E1102"), "\n",
      "┠─ ", t("Run again with {flag} to bypass this prompt.", { flag = flag }), "\n")
    for _ = 1, 5 do
      out:write("┗ ", t("Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > ",
        { kind = kind }))
      out:flush()
      local line = input:read("*l")
      if not line then return false end
      line = line:gsub("^%s+", ""):gsub("%s+$", "")
      if line == "y" or line == "Y" or line == "yes" then return true end
      if line == "n" or line == "N" or line == "no" then return false end
      if line == "A" then
        everything[kind] = true
        return true
      end
      out:write(t("Unrecognized answer: type y, n or A."), "\n")
    end
    return false
  end

  -- `shown`: what a message calls the value (a path as the script wrote it).
  function self.check(kind, value, api, shown)
    local named = permissions.show(shown or value)
    api = permissions.line(api)
    if permissions.granted(request.grants, kind, value) or everything[kind] then
      if record then record("perm", permissions.key(kind, value), "allowed") end
      return true
    end
    local key = kind .. "\0" .. tostring(value)
    if decided[key] == nil then
      if interactive == nil then
        local tty = require("@std.tty")
        interactive = not request.grants.no_prompt
          and (request.interactive or (tty.is_terminal(io.stdin) and tty.is_terminal(io.stderr)))
      end
      decided[key] = interactive and ask(kind, named, api) or false
    end
    if record then record("perm", permissions.key(kind, value), decided[key] and "allowed" or "denied") end
    if decided[key] then return true end
    local flag, entry = permissions.hint(kind, named)
    local prefix = request.label and (permissions.line(request.label) .. ": ") or ""
    local target = value and t(" to {target}", { target = named }) or ""
    -- A dependency's request is granted by flags and prompts alone: the root's [build] allow is not its.
    if request.dependency then
      return nil, prefix .. t("{api} needs {kind} access{target} (E1102): pass {flag}",
        { api = api, kind = kind, target = target, flag = flag })
    end
    return nil,
      prefix ..
      t('{api} needs {kind} access{target} (E1102): pass {flag}, or add "{entry}" to allow in [build] of Luna.toml', {
        api = api,
        kind = kind,
        target = target,
        flag = flag,
        entry = entry,
      })
  end

  return self
end

return permissions
