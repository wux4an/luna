-- `luna run tests/run/cc.lua <dir>`: compiles with @std.cc from Lua.
local cc = require("@std.cc")
local out = assert(arg[1], "usage: luna run tests/run/cc.lua <dir>")

assert(cc.run({"cc", "-O2", "tests/compiler/src/hello.c", "-o", out .. "/hello"}) == 0,
       "cc.run did not compile hello.c")
assert(cc.run({"c++", "-O2", "tests/compiler/src/hello.cpp", "-o", out .. "/hello_cpp"}) == 0,
       "cc.run did not compile hello.cpp")
assert(cc.run({"cc", "-c", "tests/compiler/src/broken.c", "-o", out .. "/broken.o"}) ~= 0,
       "cc.run should fail with broken.c")

local ok, err = pcall(cc.run, {})
assert(not ok and err:find("empty argv"), "cc.run({}) should reject an empty argv")
