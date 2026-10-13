-- @std.http.middleware: the middlewares (docs/specs/std-http.md,
-- "Middleware"), each `function(c, next)`, by group in
-- src/std/http/internal/mw_<group>.lua.

---@class std.http.middleware
local M = {}

for _, group in ipairs({require("@std.http.internal.mw_basic"), require("@std.http.internal.mw_security"),
                        require("@std.http.internal.mw_auth"), require("@std.http.internal.mw_traffic"),
                        require("@std.http.internal.mw_content"), require("@std.http.internal.mw_ops")}) do
    for name, fn in pairs(group) do
        if name:sub(1, 1) ~= "_" then M[name] = fn end
    end
end

return M
