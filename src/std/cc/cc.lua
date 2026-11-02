---@meta
-- @std.cc: luna's C/C++ compiler from Lua (src/std/cc/native.c).
-- It only exists inside luna (`luna run`); it cannot go into a binary.

---@class std.cc
local cc = {}

--- Runs `luna <argv...>` as a separate process and returns its exit code.
--- It is the backend's C API mirrored 1:1: `argv[1]` is "cc" or "c++" and
--- the rest are Clang flags.
---
--- ```lua no-run
--- local cc = require("@std.cc")
--- assert(cc.run({"cc", "-O2", "main.c", "-o", "main"}) == 0)
--- ```
---@param argv string[]
---@return integer? code exit code (128 + signal if a signal killed it)
---@return string? err message if the process could not be started
function cc.run(argv) end

return cc
