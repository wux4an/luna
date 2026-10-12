-- The benchmark's server (by hand, with load.lua): a hello world on
-- 127.0.0.1:18080, one process.
--   luna run tests/std/http_data/bench/server.lua &
--   luna run tests/std/http_data/bench/load.lua 50 5
local server = require("@std.http.server")
local app = server.app()
app:get("/", function(c) return c:text("hello, luna") end)
assert(app:listen("127.0.0.1:18080", {banner = false}))
