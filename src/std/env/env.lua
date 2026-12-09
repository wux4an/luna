-- Reads and changes environment variables, directories, the platform and the process.
-- It covers the user's directories and the identity of the process.
--
-- Absence is not an error: [`get`] returns the default when a variable is not
-- set. Functions that can fail return `nil, message, code`; wrong arguments
-- raise. Changes made with [`set`] and [`unset`] are seen by `os.getenv` and by
-- the programs that [`@std.process`] starts.
--
-- # Examples
--
-- ```lua
-- local env = require("@std.env")
-- local port = tonumber(env.get("APP_PORT", "8080"))
-- port --> 8080
-- env.expand("$HOME/.config/${APP:-luna}", {HOME = "/home/ada"}) --> "/home/ada/.config/luna"
-- ```
--
-- # Topics
--
-- ## Variables
-- - [`get`]
-- - [`set`]
-- - [`unset`]
-- - [`all`]
-- - [`expand`]
--
-- ## Directories
-- - [`cwd`]
-- - [`chdir`]
-- - [`temp_dir`]
-- - [`config_dir`]
-- - [`cache_dir`]
-- - [`data_dir`]
-- - [`state_dir`]
--
-- ## The user
-- - [`home`]
-- - [`user`]
--
-- ## The platform
-- - [`std.env.os`]
-- - [`std.env.arch`]
-- - [`std.env.target`]
-- - [`hostname`]
-- - [`cpus`]
--
-- ## The process
-- - [`pid`]
-- - [`ppid`]
-- - [`uid`]
-- - [`gid`]
-- - [`executable`]

-- (Developer note: the native core is src/std/env/native.c (@std.env.native);
-- the spec is internals/specs/std-env.md.)
local core = require("@std.env.native")

-- (Windows keeps its variables in a block of its own, where a value may be empty: `os.getenv` would not see those)
local getenv = core.get or os.getenv

---@class std.env
local env = {}

local function check(n, func, value, expected)
  if type(value) ~= (expected or "string") then
    error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected or "string", type(value)), 3)
  end
end

--- The operating system that the code runs on: `"linux"`.
env.os = core.os
--- The architecture, as `luna build --target` names it, such as `"amd64"`.
--- The names are `"amd64"`, `"arm64"` and `"rv64"`. In a binary, it is the target the binary was built for.
env.arch = core.arch
--- The target, `env.os .. "/" .. env.arch`, such as `"linux/arm64"`.
env.target = core.os .. "/" .. core.arch

--- Returns the value of a variable, or `default` when the variable is not set.
---
--- An empty value is a value: it is returned as it is.
---
--- # Examples
---
--- ```lua
--- tonumber(env.get("APP_PORT", "8080")) --> 8080
--- ```
---
--- With the variable set:
---
--- ```lua
--- # assert(env.set("APP_PORT", "9000"))
--- env.get("APP_PORT") --> "9000"
--- ```
---@param name string the variable's name
---@param default? string returned when the variable is not set; `nil` by default
---@return string? value the value of the variable
function env.get(name, default)
  check(1, "get", name)
  local value = getenv(name)
  if value == nil then
    return default
  end
  return value
end

--- Sets a variable for this process and for the programs it starts.
---
--- The name must not be empty, and must not hold `=` or a NUL byte.
---
--- # Examples
---
--- ```lua
--- assert(env.set("APP_MODE", "production"))
--- env.get("APP_MODE") --> "production"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `name` is empty, or holds `=` or a NUL byte; or `value` holds a NUL byte.
---
--- ```lua
--- local ok, message, code = env.set("BAD=NAME", "x")
--- code --> "invalid"
--- ```
---@param name string the variable's name
---@param value string the value to set
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.set(name, value)
  check(1, "set", name)
  check(2, "set", value)
  return core.set(name, value)
end

--- Removes a variable. Removing a variable that is not set is fine.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("APP_TOKEN", "not-a-real-token"))
--- assert(env.unset("APP_TOKEN"))
--- env.get("APP_TOKEN") --> nil
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `name` is empty, or holds `=` or a NUL byte.
---@param name string the variable's name
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.unset(name)
  check(1, "unset", name)
  return core.unset(name)
end

--- Returns a copy of the whole environment, as a table of names to values.
---
--- Changes to the copy do not change the environment.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("APP_REGION", "eu-west"))
--- local copy = env.all()
--- copy.APP_REGION = nil
--- env.get("APP_REGION") --> "eu-west"
--- ```
---@return table<string, string> vars the variables and their values
function env.all()
  return core.all()
end

--- Replaces the variables in `text`, and returns the result.
---
--- `$NAME` and `${NAME}` become the value of `NAME`, or `""` when it is not set.
--- `${NAME:-default}` becomes `default` when `NAME` is not set or is empty. `$$`
--- becomes `$`. Anything else is kept as written: there is no other shell syntax.
---
--- The values come from `lookup`, a table or a function that takes a name, or
--- from the environment when `lookup` is nil.
---
--- # Examples
---
--- ```lua
--- env.expand("$HOST:${PORT:-8080}", {HOST = "example.com"}) --> "example.com:8080"
--- ```
---
--- A `$$` is a dollar sign, and an unknown name is empty:
---
--- ```lua
--- env.expand("cost: $$5 for [$MISSING]", {}) --> "cost: $5 for []"
--- ```
---@param text string the text to expand
---@param lookup? table<string, string>|fun(name: string): string? where the values come from; the environment by default
---@return string expanded the text with its variables replaced
function env.expand(text, lookup)
  check(1, "expand", text)
  local source
  if lookup == nil then
    source = getenv
  elseif type(lookup) == "table" then
    source = function(name) return lookup[name] end
  elseif type(lookup) == "function" then
    source = lookup
  else
    check(2, "expand", lookup, "table or function")
  end
  local function value(name)
    local v = source(name)
    return type(v) == "string" and v or ""
  end
  local out, i = {}, 1
  while i <= #text do
    local dollar = text:find("$", i, true)
    if not dollar then
      out[#out + 1] = text:sub(i)
      break
    end
    out[#out + 1] = text:sub(i, dollar - 1)
    local after = text:sub(dollar + 1, dollar + 1)
    if after == "$" then
      out[#out + 1] = "$"
      i = dollar + 2
    elseif after == "{" then
      local close = text:find("}", dollar + 2, true)
      local inner = close and text:sub(dollar + 2, close - 1) or ""
      local name, default = inner:match("^([%a_][%w_]*):%-(.*)$")
      if not name then
        name = inner:match("^([%a_][%w_]*)$")
      end
      if not name then
        out[#out + 1] = "$" -- not a reference: kept as written
        i = dollar + 1
      else
        local v = value(name)
        if default and v == "" then
          v = default
        end
        out[#out + 1] = v
        i = close + 1
      end
    else
      local name = text:match("^[%a_][%w_]*", dollar + 1)
      if name then
        out[#out + 1] = value(name)
        i = dollar + 1 + #name
      else
        out[#out + 1] = "$"
        i = dollar + 1
      end
    end
  end
  return table.concat(out)
end

--- Returns the current directory, as an absolute path.
---
--- # Examples
---
--- ```lua
--- env.cwd():sub(1, 1) --> "/"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` only when the directory cannot be read, for
--- example after it was removed.
---@return string? dir the current directory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.cwd()
  return core.cwd()
end

--- Changes the current directory of this process.
---
--- Relative paths that come after it start from that directory.
---
--- # Examples
---
--- ```lua
--- local here = env.cwd()
--- assert(env.chdir("/"))
--- env.cwd() --> "/"
--- assert(env.chdir(here))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `dir` does not exist.
--- - `not_dir`: `dir` is a file.
--- - `permission`: `dir` cannot be entered.
---
--- ```lua
--- local ok, message, code = env.chdir("missing-dir")
--- code --> "not_found"
--- ```
---@param dir string the directory to change to
---@return true? ok always `true` on success
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.chdir(dir)
  check(1, "chdir", dir)
  return core.chdir(dir)
end

--- Returns the name of the host.
---
--- # Examples
---
--- ```lua
--- type(env.hostname()) --> "string"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system does not give the name. The
--- code tells why.
---@return string? name the host name
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.hostname()
  return core.hostname()
end

--- Returns the home directory: `$HOME`, or else the home of the user in the user database.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- env.home() --> "/home/ada"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `$HOME` is not set, and the user database has no home for the user.
---@return string? dir the home directory
---@return string? message why it failed
---@return string? code `not_found` if neither knows it
function env.home()
  local home = getenv("HOME")
  if home and home ~= "" then
    return home
  end
  return core.passwd("dir", "env.home")
end

--- Returns the name of the user: `$USER`, or else the name in the user database.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("USER", "ada"))
--- env.user() --> "ada"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: `$USER` is not set, and the user database has no name for the user.
---@return string? name the user's name
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.user()
  local user = getenv("USER")
  if user and user ~= "" then
    return user
  end
  return core.passwd("name", "env.user")
end

--- Returns the directory for temporary files: `$TMPDIR`, or `/tmp`. On Windows, with no `$TMPDIR`, it is the
--- user's `%TEMP%` (or `%TMP%`), with `/` for the separator.
---
--- An empty `$TMPDIR` is ignored. Nothing is created.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("TMPDIR", "/var/tmp/ada"))
--- env.temp_dir() --> "/var/tmp/ada"
--- # assert(env.unset("TMPDIR"))
--- env.temp_dir() --> "/tmp"
--- ```
---@return string dir the directory for temporary files
function env.temp_dir()
  local dir = getenv("TMPDIR")
  if (not dir or dir == "") and package.config:sub(1, 1) == "\\" then
    -- (Windows: the user's temporary directory)
    dir = getenv("TEMP") or getenv("TMP") or ((getenv("SYSTEMROOT") or "C:/Windows") .. "/Temp")
    dir = dir:gsub("\\", "/")
  end
  if dir and dir ~= "" then
    return dir
  end
  return "/tmp"
end

-- An XDG base directory: the variable when it is absolute (the XDG spec
-- ignores relative values), else `default` under the home directory.
local function xdg(variable, default, func)
  local value = getenv(variable)
  if value and value:sub(1, 1) == "/" then
    return value
  end
  local home, err, code = env.home()
  if not home then
    return nil, (tostring(err):gsub("^env%.home", func)), code
  end
  return (home == "/" and "" or home) .. "/" .. default
end

--- Returns the directory for configuration files: `$XDG_CONFIG_HOME`, or `~/.config`.
---
--- A `$XDG_CONFIG_HOME` that is not an absolute path is ignored, as the XDG
--- specification says. Only the path is computed: nothing is created.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- # assert(env.unset("XDG_CONFIG_HOME"))
--- env.config_dir() --> "/home/ada/.config"
--- # assert(env.set("XDG_CONFIG_HOME", "/srv/config"))
--- env.config_dir() --> "/srv/config"
--- # assert(env.unset("XDG_CONFIG_HOME"))
--- ```
---
--- A relative value is ignored:
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- assert(env.set("XDG_CONFIG_HOME", "relative/config"))
--- env.config_dir() --> "/home/ada/.config"
--- assert(env.unset("XDG_CONFIG_HOME"))
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the home directory is needed and cannot be found (see [`home`]).
---@return string? dir the configuration directory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.config_dir()
  return xdg("XDG_CONFIG_HOME", ".config", "env.config_dir")
end

--- Returns the directory for cached files: `$XDG_CACHE_HOME`, or `~/.cache`.
---
--- A `$XDG_CACHE_HOME` that is not an absolute path is ignored. Only the path is
--- computed: nothing is created.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- # assert(env.unset("XDG_CACHE_HOME"))
--- env.cache_dir() --> "/home/ada/.cache"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the home directory is needed and cannot be found (see [`home`]).
---@return string? dir the cache directory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.cache_dir()
  return xdg("XDG_CACHE_HOME", ".cache", "env.cache_dir")
end

--- Returns the directory for application data: `$XDG_DATA_HOME`, or `~/.local/share`.
---
--- A `$XDG_DATA_HOME` that is not an absolute path is ignored. Only the path is
--- computed: nothing is created.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- # assert(env.unset("XDG_DATA_HOME"))
--- env.data_dir() --> "/home/ada/.local/share"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the home directory is needed and cannot be found (see [`home`]).
---@return string? dir the data directory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.data_dir()
  return xdg("XDG_DATA_HOME", ".local/share", "env.data_dir")
end

--- Returns the directory for state: `$XDG_STATE_HOME`, or `~/.local/state`.
---
--- A `$XDG_STATE_HOME` that is not an absolute path is ignored. Only the path is
--- computed: nothing is created.
---
--- # Examples
---
--- ```lua
--- # assert(env.set("HOME", "/home/ada"))
--- # assert(env.unset("XDG_STATE_HOME"))
--- env.state_dir() --> "/home/ada/.local/state"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the home directory is needed and cannot be found (see [`home`]).
---@return string? dir the state directory
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.state_dir()
  return xdg("XDG_STATE_HOME", ".local/state", "env.state_dir")
end

--- Returns the process id of this process.
---
--- # Examples
---
--- ```lua
--- env.pid() > 0 --> true
--- ```
---@return integer pid the process id
function env.pid()
  return core.pid()
end

--- Returns the process id of the parent of this process.
---
--- # Examples
---
--- ```lua
--- env.ppid() > 0 --> true
--- ```
---@return integer ppid the parent's process id
function env.ppid()
  return core.ppid()
end

--- Returns the real user id of this process.
---
--- # Examples
---
--- ```lua
--- env.uid() >= 0 --> true
--- ```
---@return integer uid the real user id
function env.uid()
  return core.uid()
end

--- Returns the real group id of this process.
---
--- # Examples
---
--- ```lua
--- env.gid() >= 0 --> true
--- ```
---@return integer gid the real group id
function env.gid()
  return core.gid()
end

--- Returns how many processors this process may run on, at least 1.
---
--- The count comes from the CPU affinity of the process, which a container or
--- `taskset` can limit. Use it to size a pool of workers.
---
--- # Examples
---
--- ```lua
--- env.cpus() >= 1 --> true
--- ```
---@return integer count the processors this process may use
function env.cpus()
  return core.cpus()
end

--- Returns the absolute path of the running program.
---
--- Under `luna run` it is the path of `luna`. In a binary, it is the program itself.
---
--- # Examples
---
--- ```lua
--- env.executable():match("[^/]+$") --> "luna"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the system does not give the path.
---@return string? path the absolute path of the program
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function env.executable()
  return core.executable()
end

return env
