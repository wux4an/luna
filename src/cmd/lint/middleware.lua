-- The linter as a middleware (docs/specs/luna-lint.md): `luna build`
-- checks the program before compiling it (an error-level lint stops the
-- build), and a failing `luna run` or `luna test` adds what the linter
-- finds on the failing line. Off with `LUNA_LINT=off`, `--no-lint` or
-- `[lint] enabled = false`; also silent when LuaLS is not installed.
local codes = require("luna.cmd.diagnostics.codes")
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")

local middleware = {}

local OFF = {off = true, ["0"] = true, ["false"] = true, no = true}

---Whether the linter may run: `LUNA_LINT` is not off, the project (if
---any) does not disable it, and LuaLS is installed.
---@param project? table a loaded Luna.toml
---@return boolean
function middleware.enabled(project)
    local setting = os.getenv("LUNA_LINT")
    if setting and OFF[setting:lower()] then return false end
    if project and project.lint and project.lint.enabled == false then return false end
    return require("luna.cmd.lib.luals").home() ~= nil
end

---The project whose Luna.toml is at `root`, or nil (none, or a broken one:
---the command reports that itself).
---@param root? string
---@return table?
function middleware.project(root)
    if not root or not fs.is_file(root .. "/Luna.toml") then return nil end
    return (require("luna.cmd.lib.config").load(root))
end

-- After a failure, the linter gets this long (seconds) and files this
-- large (bytes) at most: an error is never held up by its explanation.
local EXPLAIN_TIMEOUT, EXPLAIN_SIZE = 10, 512 * 1024

-- The diagnostics of `file` and the modules it requires, at the project's
-- levels; nil when LuaLS fails (the middleware then says nothing).
local function check(file, project, timeout)
    local levels = require("luna.cmd.lint.levels").resolve(project and project.lint.levels)
    return (require("luna.cmd.lint.engine").run({paths = {file}, project = project, levels = levels,
        language = t.language, closure = true, timeout = timeout}))
end

---Before `luna build`: lints the program (the entry and what it requires).
---Each error-level diagnostic is printed to stderr in full, warnings as
---one line that counts them. Returns the number of errors.
---@param entry string
---@param project? table
---@param depth integer colors of stderr
---@return integer errors
function middleware.gate(entry, project, depth)
    local diagnostics = check(entry, project)
    if not diagnostics then return 0 end
    local render = require("luna.cmd.diagnostics.render")
    local from_cwd = require("luna.cmd.lib.paths").from_cwd
    local engine = require("luna.cmd.lint.engine")
    local errors, warnings = 0, 0
    for _, d in ipairs(diagnostics) do
        if d.level == "deny" then
            errors = errors + 1
            io.stderr:write(render.pretty(engine.item(d), {display = from_cwd(d.file), depth = depth}), "\n")
        else
            warnings = warnings + 1
        end
    end
    if warnings > 0 then
        require("luna.cmd.lib.ui").warn(t("{count} lint warning(s) in the program: `luna lint` shows them",
            {count = warnings}), "W0401")
    end
    return errors
end

---After a failure at `file:line`: what the linter finds on that line, as
---`help:` lines (`= help: found by the linter: L1002 undefined-field: …`).
---@param file string the failing file (absolute, or relative to the cwd)
---@param line integer
---@param project? table
---@return string[] notes
function middleware.explain(file, line, project)
    local notes = {}
    local info = fs.stat(file)
    if not info or info.size > EXPLAIN_SIZE then return notes end
    for _, d in ipairs(check(file, project, EXPLAIN_TIMEOUT) or {}) do
        if d.file == fs.absolute(file) and d.line == line and d.code then
            local entry = codes.get(d.code)
            notes[#notes + 1] = t("found by the linter: {code} {name}: {message}", {code = d.code,
                name = entry and entry.name or d.name, message = (d.message:match("^[^\n]*"))})
        end
    end
    return notes
end

return middleware
