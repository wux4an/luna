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

-- A fresh directory for one run under luna's cache, and the shared meta
-- directory (LuaLS writes its standard library's definitions there once).
local function workspace()
    local cache, err = require("luna.cmd.build.runtime").cache_dir()
    if not cache then return nil, err end
    local base = cache .. "/luals"
    local ok, mkdir_err = fs.mkdir(base .. "/meta", {parents = true})
    if not ok then return nil, mkdir_err end
    local run = ("%s/run-%d"):format(base, internal.pid())
    fs.remove(run, {recursive = true})
    ok, mkdir_err = fs.mkdir(run, {parents = true})
    if not ok then return nil, mkdir_err end
    return run, base .. "/meta"
end

-- luna's settings for LuaLS, written into the run's directory.
local function settings(home, run)
    local path = run .. "/config.json"
    local ok, err = fs.write(path, json.encode({
        ["runtime.version"] = "Lua 5.1",
        ["workspace.library"] = {home .. "/luna/library"},
        ["runtime.plugin"] = home .. "/luna/plugin.lua",
    }))
    if not ok then return nil, err end
    return path
end

local function from_uri(uri)
    return (uri:gsub("^file://", ""):gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

---The diagnostics of every Lua file under `dir`, sorted by file and line:
---`{file, line, column, code, severity, message}` (lines and columns
---from 1); nil and a message when LuaLS cannot run.
---@param dir string
---@return table[]? diagnostics
---@return string? message
function luals.check(dir)
    local home, err = luals.home()
    if not home then return nil, err end
    local absolute = assert(fs.absolute(dir))
    local run, meta = workspace()
    if not run then return nil, meta end
    local config, config_err = settings(home, run)
    if not config then return nil, config_err end
    local result, run_err = process.run({home .. "/bin/lua-language-server", "--check=" .. absolute,
        "--check_format=json", "--checklevel=Information", "--configpath=" .. config,
        "--logpath=" .. run, "--metapath=" .. meta})
    local report = fs.read(run .. "/check.json")
    fs.remove(run, {recursive = true})
    if not result then return nil, run_err end
    if not report then
        return nil, t("LuaLS failed (exit code {code}): {output}", {code = tostring(result.code),
            output = (result.stderr ~= "" and result.stderr or result.stdout):match("[^\n]*$") or ""})
    end
    local diagnostics = {}
    for uri, list in pairs(json.decode(report) or {}) do
        for _, d in ipairs(list) do
            diagnostics[#diagnostics + 1] = {file = from_uri(uri), line = d.range.start.line + 1,
                column = d.range.start.character + 1, code = d.code, severity = d.severity, message = d.message}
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
