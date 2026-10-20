-- luna's plugin for LuaLS (docs/specs/luals.md), installed as
-- lib/luna/tools/luals/luna/plugin.lua and run inside LuaLS, not luna.
-- `require("std.x")` is `require("@std.x")`, as luna's runtime aliases it;
-- `@std.x` itself resolves from the library next to this file
-- (luna/library/@std/x.lua). Internal parts have no `std.` alias.
local furi = require("file-uri")

local here = debug.getinfo(1, "S").source:sub(2):match("^(.*)/[^/]*$")
local LIBRARY = here .. "/library"

---@diagnostic disable-next-line: lowercase-global
function ResolveRequire(_, name)
    local module = name:match("^std%.(.+)$")
    -- Names only (a.b.c), and never an internal part: those have no std.
    -- alias (only @std code may require them, as @std.x.internal.y).
    if not module or not module:match("^[%w_]+$") and not module:match("^[%w_]+%.[%w_.]*[%w_]$")
        or module:find("..", 1, true) or ("." .. module .. "."):find(".internal.", 1, true) then
        return nil
    end
    local file = LIBRARY .. "/@std/" .. module:gsub("%.", "/") .. ".lua"
    local handle = io.open(file, "rb")
    if not handle then return nil end
    handle:close()
    return {furi.encode(file)}
end

-- luna's own lints (docs/specs/luna-lint.md): each a module of
-- diagnostics/ next to this file, registered as LuaLS's are (a severity, a
-- file status and a name `---@diagnostic` comments know). Their level is
-- luna's: luna lint keeps or drops what they report.
local diagnostic = require("proto.diagnostic")
local define = require("proto.define")

-- Each a module of diagnostics/ (codes in src/cmd/diagnostics/codes/: the
-- xx50+ of each range); luna.lint is what they share.
local LINTS = {
    "missing-std-module", "thread-upvalue", "embed-unresolved", "format-arguments", "int64-number-compare",
    "unchecked-result", "non-literal-require", "pcall-of-call", "self-assignment",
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
diagnostic.register(LINTS)({group = "luna", severity = "Warning", status = "Any"})
