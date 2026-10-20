-- LuaLS, luna's companion (docs/specs/luals.md): found next to luna in
-- lib/luna/tools/luals/ (never on the host's PATH) and run with luna's
-- settings: Lua 5.1, @std as a library, luna's plugin. Its logs and
-- generated meta live in luna's cache, never in the project or the install.
local fs = require("@std.fs")
local internal = require("luna.internal")
local json = require("@std.json")
local process = require("@std.process")
local t = require("luna.cmd.lib.i18n")

local luals = {}

---The install's directory, or nil and a message when it is missing.
---@param prefix? string luna's install prefix (default: this luna's)
---@return string? home
---@return string? message
function luals.home(prefix)
    local home = (prefix or internal.prefix()) .. "/lib/luna/tools/luals"
    if not fs.is_file(home .. "/bin/lua-language-server") then
        return nil, t("LuaLS is not installed in {path} (build luna with xmake)", {path = home})
    end
    return home
end

-- LuaLS's version, from the changelog it shows with --version.
local function version_of(home)
    local text = fs.read(home .. "/changelog.md") or ""
    return text:match("## (%d+%.%d+%.%d+)") or "unknown"
end

-- A fresh directory for one run under luna's cache (unique, never another
-- run's), and the meta directory of this LuaLS version (LuaLS writes its
-- standard library's definitions there once).
local function workspace(home)
    local cache, err = require("luna.cmd.build.runtime").cache_dir()
    if not cache then return nil, err end
    local base = cache .. "/luals"
    local meta = base .. "/meta-" .. version_of(home)
    local ok, mkdir_err = fs.mkdir(meta, {parents = true})
    if not ok then return nil, mkdir_err end
    local run, run_err = fs.temp_dir({dir = base, prefix = "run-"})
    if not run then return nil, run_err end
    return run, meta
end

---luna's settings for LuaLS: Lua 5.1, @std as a library, luna's plugin,
---and modules found only as `luna run` finds them (`paths`, relative to
---the checked directory: `?.lua` and `lib/?.lua` by default). `globals`:
---names a host defines; `ignore`: directories left out (gitignore
---patterns); `statuses`: a diagnostic's name -> "Any!" (checked) or
---"None!" (not).
---@param home string
---@param opts? {paths?: string[], globals?: string[], ignore?: string[], statuses?: table<string, string>}
---@return table
function luals.settings(home, opts)
    opts = opts or {}
    local settings = {
        ["runtime.version"] = "Lua 5.1",
        ["runtime.path"] = opts.paths or {"?.lua", "lib/?.lua"},
        ["runtime.pathStrict"] = true,
        ["workspace.library"] = {home .. "/luna/library"},
        ["runtime.plugin"] = home .. "/luna/plugin.lua",
    }
    if opts.globals and #opts.globals > 0 then settings["diagnostics.globals"] = opts.globals end
    if opts.ignore and #opts.ignore > 0 then settings["workspace.ignoreDir"] = opts.ignore end
    if opts.statuses then settings["diagnostics.neededFileStatus"] = opts.statuses end
    return settings
end

local function from_uri(uri)
    return (uri:gsub("^file://", ""):gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

-- The last line with text in a process's output.
local function last_line(result)
    local last
    for line in ((result.stderr or "") .. "\n" .. (result.stdout or "")):gmatch("[^\n]+") do
        if line:find("%S") then last = line end
    end
    return last or ""
end

---The diagnostics of `path` (a directory: every Lua file under it; a
---file: that file, with its directory's modules), sorted by file and
---line: `{file, line, column, code, severity, message}` (lines and columns
---from 1); nil and a message when LuaLS cannot run or its report cannot
---be read.
---@param path string
---@param opts? {paths?: string[], globals?: string[], ignore?: string[], statuses?: table<string, string>, timeout?: number, locale?: string} the settings (see `luals.settings`), `timeout`: seconds (default 600), `locale`: LuaLS's language for its messages (en-us, es-419, pt-br…)
---@return table[]? diagnostics
---@return string? message
function luals.check(path, opts)
    opts = opts or {}
    local home, err = luals.home()
    if not home then return nil, err end
    local absolute = fs.absolute(path)
    local info = absolute and fs.stat(absolute)
    if not info then return nil, t("cannot read {path}", {path = path}) end
    local dir, only = absolute, nil
    if info.type ~= "dir" then
        dir, only = absolute:match("^(.*)/[^/]*$"), absolute
    end
    local run, meta = workspace(home)
    if not run then return nil, meta end
    local config = run .. "/config.json"
    local ok, write_err = fs.write(config, json.encode(luals.settings(home, opts)))
    if not ok then
        fs.remove(run, {recursive = true})
        return nil, write_err
    end
    local result, run_err = process.run({home .. "/bin/lua-language-server", "--check=" .. dir,
        "--check_format=json", "--checklevel=Hint", "--configpath=" .. config,
        "--logpath=" .. run, "--metapath=" .. meta, "--locale=" .. (opts.locale or "en-us")},
        {timeout = opts.timeout or 600})
    local report = fs.read(run .. "/check.json")
    fs.remove(run, {recursive = true})
    if not result then return nil, run_err end
    if result.timed_out then
        return nil, t("LuaLS did not finish in {seconds} s", {seconds = opts.timeout or 600})
    end
    -- --check exits 1 when it found problems, 0 when it found none.
    if not report or (result.code ~= 0 and result.code ~= 1) then
        return nil, t("LuaLS failed (exit code {code}): {output}", {code = tostring(result.code),
            output = last_line(result)})
    end
    local decoded, decode_err = json.decode(report)
    if type(decoded) ~= "table" then
        return nil, t("LuaLS's report cannot be read: {message}", {message = tostring(decode_err)})
    end
    local diagnostics = {}
    for uri, list in pairs(decoded) do
        local file = from_uri(uri)
        if not only or file == only then
            for _, d in ipairs(list) do
                diagnostics[#diagnostics + 1] = {file = file, line = d.range.start.line + 1,
                    column = d.range.start.character + 1, end_line = d.range["end"].line + 1,
                    end_column = d.range["end"].character, code = d.code, severity = d.severity,
                    message = d.message}
            end
        end
    end
    table.sort(diagnostics, function(a, b)
        if a.file ~= b.file then return a.file < b.file end
        if a.line ~= b.line then return a.line < b.line end
        return a.column < b.column
    end)
    return diagnostics
end

---Runs one of luna's scripts inside LuaLS (its Lua 5.5 with bee.lua,
---lpeglabel and code_format), with `args` in `...`.
---@param script string
---@param args? string[]
---@return table? result `process.run`'s
---@return string? message
function luals.run_script(script, args)
    local home, err = luals.home()
    if not home then return nil, err end
    local argv = {home .. "/bin/lua-language-server", script}
    for _, a in ipairs(args or {}) do argv[#argv + 1] = a end
    return process.run(argv)
end

return luals
