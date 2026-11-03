-- The middlewares of a server: functions that wrap the handlers, to log,
-- recover, secure, authenticate, limit, cache, compress, serve files and more.
--
-- A middleware is a function `(c, next)`. `next()` runs the rest of the chain
-- and returns its response, which the middleware may change. A middleware can
-- also return a response of its own, or an error, and then the chain stops.
-- A server takes them with its `use` method.
--
-- # Examples
--
-- ```lua no-run
-- # local app ---@type any
-- # local function check_key(key) return key == "not-a-real-key" end
-- local mw = require("@std.http.middleware") --[[@as any]]
-- app:use(mw.logger())
-- app:use("/api", mw.key_auth({header = "X-API-Key", validate = check_key}))
-- ```
--
-- The middlewares, by group:
--
-- - Basics: `logger`, `recover`, `request_id`, `response_time`, `timeout`,
--   `body_limit` and `skip`.
-- - Security: `helmet`, `cors`, `csrf`, `host_authorization` and
--   `encrypt_cookie`.
-- - Authentication: `basic_auth`, `key_auth`, `jwt_sign`, `jwt`,
--   `memory_store` and `file_store`.
-- - Traffic: `limiter`, `idempotency`, `cache` and `etag`.
-- - Content: `compress`, `decompress`, `static` and `favicon`.
-- - Routes and operation: `rewrite`, `redirect`, `trailing_slash`,
--   `method_override`, `healthcheck`, `metrics`, `paginate` and `body_dump`.

-- Each group is a file of src/std/http/internal/mw_<group>.lua, and the
-- specification is internals/specs/std-http.md ("Middleware").

---The table of the middlewares, one field for each name above.
---@class std.http.middleware
local M = {}

for _, group in ipairs({ require("@std.http.internal.mw_basic"), require("@std.http.internal.mw_security"),
  require("@std.http.internal.mw_auth"), require("@std.http.internal.mw_traffic"),
  require("@std.http.internal.mw_content"), require("@std.http.internal.mw_ops") }) do
  for name, fn in pairs(group) do
    if name:sub(1, 1) ~= "_" then M[name] = fn end
  end
end

return M
