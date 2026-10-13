-- @std.http.middleware: the middlewares (docs/specs/std-http.md,
-- "Middleware"), each `function(c, next)`, by group in
-- src/std/http/internal/mw_<group>.lua.

---@class std.http.middleware
local M = {}

for _, group in ipairs({require("@std.http.internal.mw_basic")}) do
    for name, fn in pairs(group) do M[name] = fn end
end

return M
