---@meta
-- Runs luna's C and C++ compilers from a script, as `luna cc` and
-- `luna c++` do on the command line.
--
-- Only `luna run` has this module: a program made by `luna build` cannot
-- use it. Each call starts a separate process and waits for it, so the
-- compiler's global state never stays in the script.
--
-- # Examples
--
-- ```lua no-run
-- local code = cc.run({"cc", "-O2", "main.c", "-o", "main"})
-- assert(code == 0, "the compiler failed")
-- ```

-- (Developer notes: the native core is src/std/cc/native.c (luaopen_std_cc);
-- luna build refuses the module in src/cmd/build/resolve.lua.)

---@class std.cc
local cc = {}

--- Runs `luna` with `argv` in a separate process and returns its exit code.
---
--- `argv[1]` is the tool, `"cc"` or `"c++"`, and the rest are its arguments,
--- as on the command line. A compile error is an exit code, not a raised
--- error.
---
--- # Examples
---
--- ```lua no-run
--- local code = cc.run({"cc", "-O2", "main.c", "-o", "main"})
--- assert(code == 0, "the compiler failed")
--- ```
---
--- With the C++ compiler:
---
--- ```lua no-run
--- assert(cc.run({"c++", "-std=c++17", "app.cpp", "-o", "app"}) == 0)
--- ```
---
--- # Raises
---
--- Raises if `argv` is not a table, is empty or holds a value that is not a
--- string.
---
--- ```lua should-raise
--- cc.run({})
--- ```
---
--- # Notes
---
--- - Blocks the program until the compiler ends: other tasks do not run
---   meanwhile.
--- - If the process cannot start, returns `nil` and a message.
---@param argv string[] the tool, `"cc"` or `"c++"`, then its arguments
---@return integer? code the exit code; 128 plus the signal number when a signal ends the compiler
---@return string? err why the process could not be started
function cc.run(argv) end

return cc
