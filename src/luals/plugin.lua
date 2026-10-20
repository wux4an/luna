-- luna's plugin for LuaLS (docs/specs/luals.md), installed as
-- lib/luna/tools/luals/luna/plugin.lua and run inside LuaLS, not luna.
-- `require("std.x")` is `require("@std.x")`, as luna's runtime aliases it;
-- both resolve here, from the library next to this file
-- (luna/library/@std/x.lua), whatever the project's module paths. Internal
-- parts have no `std.` alias.
--
-- Checking luna's own @std (`--std-source=<src/std>` in its arguments),
-- the modules resolve to their sources (`@std.fs` -> fs/fs.lua,
-- `@std.http.server` -> http/server.lua) and luna gives no library: LuaLS
-- sees each module once.
local furi = require("file-uri")

local here = debug.getinfo(1, "S").source:sub(2):match("^(.*)/[^/]*$")
local LIBRARY = here .. "/library"

local _, _, args = ...
local SOURCE
for _, arg in ipairs(type(args) == "table" and args or {}) do
    SOURCE = type(arg) == "string" and arg:match("^%-%-std%-source=(.+)$") or SOURCE
end
-- For luna's lints (luna.lint), which ask where @std lives.
package.loaded["luna.std_source"] = SOURCE or false

-- The file of @std's module `module` (`fs`, `http.server`), or nil.
local function std_file(module)
    if not module:match("^[%w_]+$") and not module:match("^[%w_]+%.[%w_.]*[%w_]$") or module:find("..", 1, true) then
        return nil
    end
    local file
    if SOURCE then
        local first, rest = module:match("^([%w_]+)%.?(.*)$")
        file = SOURCE .. "/" .. first .. "/" .. (rest == "" and first or rest:gsub("%.", "/")) .. ".lua"
    else
        file = LIBRARY .. "/@std/" .. module:gsub("%.", "/") .. ".lua"
    end
    local handle = io.open(file, "rb")
    if not handle then return nil end
    handle:close()
    return file
end

---@diagnostic disable-next-line: lowercase-global
function ResolveRequire(_, name)
    local alias = name:match("^std%.(.+)$")
    -- `std.x`: names only, and never an internal part (those have no std.
    -- alias: only @std code may require them, as @std.x.internal.y).
    if alias and ("." .. alias .. "."):find(".internal.", 1, true) then return nil end
    -- `@std.x` too: LuaLS would look for `@std/x.lua` along runtime.path,
    -- which a project's module paths (`src/?.lua`) do not lead to.
    local module = alias or name:match("^@std%.(.+)$")
    local file = module and std_file(module)
    return file and {furi.encode(file)} or nil
end

-- luna's own lints (docs/specs/luna-lint.md): each a module of
-- diagnostics/ next to this file, with a default severity and file status
-- and a name `---@diagnostic` comments know. Their level is luna's:
-- luna lint keeps or drops what they report.
local diagnostic = require("proto.diagnostic")
local define = require("proto.define")

-- Each a module of diagnostics/ (codes in src/cmd/diagnostics/codes/: the
-- xx50+ of each range); luna.lint is what they share.
local LINTS = {
    "missing-std-module", "thread-upvalue", "embed-unresolved", "format-arguments", "int64-number-compare",
    "unchecked-result", "non-literal-require", "pcall-of-call", "self-assignment", "format-extra-arguments",
    "std-alias", "redundant-nil", "flippable-negation", "bool-comparison",
    "concat-in-loop", "table-insert-append",
}

package.preload["luna.lint"] = function() return dofile(here .. "/lint.lua") end
for _, name in ipairs(LINTS) do
    package.preload["core.diagnostics." .. name] = function()
        return dofile(here .. "/diagnostics/" .. name .. ".lua")
    end
    define.DiagnosticDefaultSeverity[name] = "Warning"
    define.DiagnosticDefaultNeededFileStatus[name] = "Any"
    diagnostic.getDiagAndErrNameMap()[name] = true
end
-- Not proto.diagnostic.register: LuaLS's --check sets every registered
-- diagnostic's status in neededFileStatus, and that table is checked
-- against the names LuaLS knew before this plugin, so one of ours would
-- drop the whole table (codestyle-check, among others, would then never
-- run). The default tables above are all a diagnostic needs.
