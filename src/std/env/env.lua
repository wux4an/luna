-- @std.env: environment variables, the current directory, the platform,
-- the user's directories and the process identity (docs/specs/std-env.md).
-- A mixed module: this file is the API; the system calls are in the native
-- core (src/std/env/native.c, @std.env.native).
--
-- Functions that can fail return `nil, message, code`
-- (docs/specs/std-conventions.md); wrong arguments raise.
local core = require("@std.env.native")

---@class std.env
local env = {}

local function check(n, func, value, expected)
    if type(value) ~= (expected or "string") then
        error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected or "string", type(value)), 3)
    end
end

--- The operating system the code runs on: `"linux"`.
env.os = core.os
--- The architecture, with `luna build --target`'s names: `"amd64"`,
--- `"arm64"` or `"rv64"`. In a binary, the one it was built for.
env.arch = core.arch
--- `env.os .. "/" .. env.arch`, e.g. `"linux/arm64"`.
env.target = core.os .. "/" .. core.arch

--- The value of a variable, or `default` (or `nil`) when it is unset. An
--- empty value is a value.
---
--- ```lua
--- local port = tonumber(env.get("PORT", "8080"))
--- ```
---@param name string
---@param default? string
---@return string?
function env.get(name, default)
    check(1, "get", name)
    local value = os.getenv(name)
    if value == nil then
        return default
    end
    return value
end

--- Sets a variable for this process and the programs it starts.
---
--- ```lua
--- assert(env.set("APP_MODE", "production"))
--- ```
---@param name string
---@param value string
---@return true? ok
---@return string? err
---@return string? code `invalid` for an empty name or one with `=`, or a NUL byte
function env.set(name, value)
    check(1, "set", name)
    check(2, "set", value)
    return core.set(name, value)
end

--- Removes a variable (removing a missing one is fine).
---@param name string
---@return true? ok
---@return string? err
---@return string? code
function env.unset(name)
    check(1, "unset", name)
    return core.unset(name)
end

--- A copy of the whole environment, `{name = value}`.
---@return table<string, string>
function env.all()
    return core.all()
end

--- `text` with `$NAME` and `${NAME}` replaced by their values (`""` when
--- unset), `${NAME:-default}` by `default` when unset or empty, and `$$`
--- by `$`. Values come from `lookup` (a table or a function) or, by
--- default, the environment. No other shell syntax.
---
--- ```lua
--- env.expand("$HOME/.config/${APP:-luna}")  --> "/home/me/.config/luna"
--- ```
---@param text string
---@param lookup? table<string, string>|fun(name: string): string?
---@return string
function env.expand(text, lookup)
    check(1, "expand", text)
    local source
    if lookup == nil then
        source = os.getenv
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

--- The current directory, absolute.
---@return string? dir
---@return string? err
---@return string? code
function env.cwd()
    return core.cwd()
end

--- Changes the current directory of this process.
---
--- ```lua
--- assert(env.chdir("build"))
--- ```
---@param dir string
---@return true? ok
---@return string? err
---@return string? code
function env.chdir(dir)
    check(1, "chdir", dir)
    return core.chdir(dir)
end

--- The host name.
---@return string? name
---@return string? err
---@return string? code
function env.hostname()
    return core.hostname()
end

--- The user's home directory: `$HOME`, else the user database.
---@return string? dir
---@return string? err
---@return string? code `not_found` if neither knows it
function env.home()
    local home = os.getenv("HOME")
    if home and home ~= "" then
        return home
    end
    return core.passwd("dir", "env.home")
end

--- The user name: `$USER`, else the user database.
---@return string? name
---@return string? err
---@return string? code
function env.user()
    local user = os.getenv("USER")
    if user and user ~= "" then
        return user
    end
    return core.passwd("name", "env.user")
end

--- The directory for temporary files: `$TMPDIR`, or `/tmp`.
---@return string
function env.temp_dir()
    local dir = os.getenv("TMPDIR")
    if dir and dir ~= "" then
        return dir
    end
    return "/tmp"
end

-- An XDG base directory: the variable when it is absolute (the XDG spec
-- ignores relative values), else `default` under the home directory.
local function xdg(variable, default, func)
    local value = os.getenv(variable)
    if value and value:sub(1, 1) == "/" then
        return value
    end
    local home, err, code = env.home()
    if not home then
        return nil, (tostring(err):gsub("^env%.home", func)), code
    end
    return (home == "/" and "" or home) .. "/" .. default
end

--- `$XDG_CONFIG_HOME`, or `~/.config`. Only computed: nothing is created.
---@return string? dir
---@return string? err
---@return string? code
function env.config_dir()
    return xdg("XDG_CONFIG_HOME", ".config", "env.config_dir")
end

--- `$XDG_CACHE_HOME`, or `~/.cache`.
---@return string? dir
---@return string? err
---@return string? code
function env.cache_dir()
    return xdg("XDG_CACHE_HOME", ".cache", "env.cache_dir")
end

--- `$XDG_DATA_HOME`, or `~/.local/share`.
---@return string? dir
---@return string? err
---@return string? code
function env.data_dir()
    return xdg("XDG_DATA_HOME", ".local/share", "env.data_dir")
end

--- `$XDG_STATE_HOME`, or `~/.local/state`.
---@return string? dir
---@return string? err
---@return string? code
function env.state_dir()
    return xdg("XDG_STATE_HOME", ".local/state", "env.state_dir")
end

--- The process id.
---@return integer
function env.pid()
    return core.pid()
end

--- The parent's process id.
---@return integer
function env.ppid()
    return core.ppid()
end

--- The real user id.
---@return integer
function env.uid()
    return core.uid()
end

--- The real group id.
---@return integer
function env.gid()
    return core.gid()
end

--- How many processors this process may run on (its CPU affinity, which
--- a container or `taskset` limits), at least 1.
---
--- ```lua
--- local workers = env.cpus()
--- ```
---@return integer
function env.cpus()
    return core.cpus()
end

--- The absolute path of the running executable: `luna` under `luna run`,
--- the program itself in a binary.
---@return string? path
---@return string? err
---@return string? code
function env.executable()
    return core.executable()
end

return env
