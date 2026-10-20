-- Modules as `luna run` finds them: <dir>/?.lua and <dir>/lib/?.lua only.
-- `pkg` (sub/pkg/init.lua) is not reachable: its wrong argument must not
-- be checked; util's (lib/util.lua) must.
local pkg = require("pkg")
local util = require("util")
print(pkg.f(1), util.g(2))
