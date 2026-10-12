-- @std.http: what the client and the server share (docs/specs/std-http.md).
-- Each side is a module of its own, @std.http.client and @std.http.server
-- (src/std/http/<module>.lua), over the parts in src/std/http/internal/
-- (@std.http.internal.<part>, for @std code only) and the native core's
-- parts (src/std/http/{h1,h2}.c).

---@class std.http
local http = {}

return http
